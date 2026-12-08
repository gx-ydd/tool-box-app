# 跨模块业务规则

> 只记录「改动会引发数据不一致」的规则。实现细节见 `docs/modules/` 下对应文档。

## 1. 任务定义 vs 任务执行实例

| 概念 | 表 | 说明 |
| --- | --- | --- |
| 任务定义 | `tasks` | 模板：标题、分类、周期规则、首次提醒时间、到期时间 |
| 执行记录 | `task_instances` | 某一次待处理：`scheduled_at`（计划时间）、`reminder_at`（实际提醒） |

- 标题/描述/分类名在实例上是**快照**，修改定义不改写历史记录。
- 执行记录查询必须 `JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL`，
  否则会出现「任务已删除但列表还在」。
- 删除任务 = 软删除（`tasks.deleted_at`），执行记录保留用于统计。

## 2. 四种「再次提醒」语义不可合并

| 语义 | 行为 | 实现 |
| --- | --- | --- |
| 稍后提醒（snooze） | 同一条执行记录改 `reminder_at` | `TaskExecutionService.snoozeInstance` |
| 周期任务 | 按周期规则生成后续**执行记录**，定义不变 | `TaskOccurrenceService.rollForward` |
| 生成下次待办 | 新建**独立任务**（`repeat=none`） | `TaskGenerationService.generate` |
| 完成并生成下次待办 | 完成旧记录 + 新建任务，同一事务 | `TaskGenerationService.generate(completeSource: true)` |

「生成下次待办」不继承完成时间、操作日志、延迟次数、到期时间。

## 3. 编辑任务的执行记录重排

提醒时间或周期规则变化时：

1. 保留一条未完成记录作为载体（优先 `snoozed`，其次最新），改期为新时间并保留其日志；
2. 其余未完成记录删除并取消通知；
3. 已完成 / 已取消的历史记录不动；
4. 表上有 `(task_id, scheduled_at)` 唯一索引，改期前先清理同时间重复行。

## 4. 通知与数据库

- SQLite 是通知状态的**唯一事实来源**，系统通知只是投影；
- 只在事务提交成功后动通知；注册失败只写 `notification_status=failed`，
  由对账重试，绝不回滚业务数据；
- 六态：`pending`/`scheduled`/`deferred`/`failed`/`cancelled`/`expired`；
- `scheduled` ≠ 已送达，不得向用户宣称「已送达」；
- 对账不写 `updated_at`。

## 5. 资产身份与合并

- 去重**只**认 `identity_key = provider|account_key|region|external_id`；
- 仅名称或 IP 相同只提示重复，不自动合并；
- 空值不得覆盖已有有效数据；
- OCR 识别结果在用户确认前是草稿，不是正式资产；
- OCR 只在本机识别，原图不落库、不上传。

## 6. 知识文档

- `knowledge_documents` 是唯一事实来源，FTS 是可重建派生索引；
- 所有写入（手动、AI、版本恢复、Markdown 导入）必须走
  `KnowledgeDocumentService`，保证 revision + 历史版本 + 标签 + 附件一致；
- 修改必须带 `base_revision`，冲突即拒绝；
- 删除为软删除，历史版本保留；
- AI 读取受 `ai_access_enabled` 与软删除过滤，FTS 结果不能直接作为上下文。

## 7. AI 操作确认

```text
AI 调用 prepare_* → 写 ai_task_operations（30 分钟有效）
   → 用户在卡片确认 → AiOperationExecutor 执行
```

- 执行前比对 `target_updated_at` / `target_task_updated_at`，
  **缺少快照即拒绝**（旧计划视为过期）；
- 计划必须带版本快照（实例 + 定义），`claimForExecution` 原子抢占；
- 批量操作保持单事务；
- AI 不允许直接写库、不允许生成 SQL、不允许读取 MFA 密钥。

## 8. AI 出站安全

- 唯一出口 `OpenAiClient.complete`，内部强制 `AiOutboundGuard`；
- 用户输入命中明确凭证（otpauth、API Key、私钥、Authorization）→ **阻止发送**；
- 业务数据、工具结果、历史消息 → 脱敏后发送；
- API Key 只出现在 HTTP `Authorization` 头，不进消息体与日志；
- 新增任何「绕过客户端的 Dio 请求」都属于违规。

## 9. MFA 安全

- 明文密钥只经 `MfaSecretStore` 读取，且必须校验 `MfaLockService` 解锁会话；
- 密钥按 `secret_ref` 寻址（历史键 `mfa.secret.v1.{id}` 兼容），更换引用必须四阶段补偿；
- 解锁状态只在内存，不持久化；`read` 不续期；
- 不向 AI、日志、通知、路由参数暴露密钥或验证码；
- 「清除内存引用」不等于物理内存安全覆写。

## 10. 备份边界

| 类型 | 包含 | 不含 |
| --- | --- | --- |
| 普通业务备份 | 任务、资产、知识库、聊天、工具偏好、检测记录 | MFA、API Key、安全存储 |
| MFA 独立备份 | `mfa_accounts`、`mfa_categories`、`asset_mfa_relations` + 密钥 | 其他业务数据 |

- 新增业务表必须登记到 `BusinessBackupPolicy`（有完整性测试兜底）；
- 恢复为合并（跳过重复）+ 单事务 + 失败回滚，附件先暂存校验再提交；
- 恢复后 `TaskService.recoverOnStartup()` 重新对齐周期记录与通知；
- 备份格式、KDF 参数、渠道 ID、包名一律不改。

## 11. 数据版本与迁移

- 应用版本（3.3.3）与数据库 schema 版本（7）独立管理；
- 已发布迁移脚本不可变，只能搬文件/改类名；
- 新增结构 = 递增版本 + 新增脚本 + 更新 `LatestSchema` + 迁移测试；
- 缺少迁移脚本立即失败；降级拒绝打开，绝不删库。
