# 备份与恢复（BACKUP）

V3.2.0 提供两类**相互独立**的备份：

| 类型 | 内容 | 格式标识 | 是否含密钥 |
| --- | --- | --- | --- |
| 普通业务数据备份 | 任务、执行记录、分类、资产、知识库（含附件与历史版本）、AI 聊天记录、工具偏好、SSL/网络检测记录 | `business_data` | 否 |
| 验证器加密备份 | MFA 账号元数据 + Base32 密钥 | `mfa_encrypted` | 是 |

普通备份**绝不包含**：MFA 密钥、MFA 元数据、资产 MFA 关联、AI API Key、安全存储内容。

> **V3.3.1 恢复语义**（详见 [V3.3.1_FIX_REPORT.md](V3.3.1_FIX_REPORT.md) P1-03）：
> - 恢复前完成版本 / 结构 / 必填字段 / 附件路径 / 大小 / SHA256 预检查；
> - 数据库写入为**整体恢复模式**：任一必要数据失败即整体回滚并返回 failed，
>   不再「行级忽略后继续提交」；
> - 主键已存在 → 跳过并单独计数；唯一约束冲突 / 外键失败 / 非法字段 → 整体失败；
> - 附件先写暂存目录并校验，再提交到正式目录；已存在时跳过不覆盖；
> - 状态为 `success` / `partial_success` / `failed`，通知同步结果单独记录；
> - 恢复后重建知识库全文索引，不导入旧设备索引；旧 AI 操作计划统一置为过期；
> - 备份表清单已补上 `knowledge_category_favorites`，并由
>   `BusinessBackupPolicy` + 完整性测试保证新增表必须显式归类。

## 1. 文件格式

统一外层容器（两种类型共用外壳）：

```json
{
  "format": "ops_backup",
  "format_version": 1,
  "backup_type": "business_data",
  "app_version": "3.2.0",
  "created_at": 1735689600000,
  "database_schema_version": 5,
  "item_count": { "tasks": 20, "task_instances": 60, "knowledge_documents": 12 },
  "encryption": {
    "algorithm": "AES-256-GCM",
    "kdf": "PBKDF2-HMAC-SHA256",
    "kdf_params": { "iterations": 120000 },
    "salt": "base64",
    "nonce": "base64"
  },
  "ciphertext": "base64",
  "authentication_tag": "base64"
}
```

- AAD：`format|format_version|backup_type|app_version|created_at|item_count 总和`；
- 修改 `item_count`、`created_at` 等任一头部字段都会导致解密失败；
- 导出的白名单表（顺序即恢复顺序，满足外键依赖）：

```text
task_categories, tasks, task_instances, task_action_logs,
assets, asset_import_batches, asset_task_links, asset_renewal_records,
knowledge_categories, knowledge_documents, knowledge_tags,
knowledge_document_tags, knowledge_document_versions, knowledge_drafts,
knowledge_files, knowledge_document_attachments, knowledge_version_attachments,
knowledge_asset_relations, knowledge_task_relations,
knowledge_task_instance_relations, knowledge_document_links,
chat_sessions, chat_messages, ai_task_operations,
tool_favorites, tool_usage_stats, tool_module_preferences,
ssl_check_records, network_check_records, backup_records
```

知识附件以 `attachment_files: [{ storage_path, bytes_base64 }]` 附带，
单个附件 ≤ 20MB、总量 ≤ 100MB。

## 2. 导出流程

1. 校验密码（≥ 8 位、两次一致、≤ 128 位）；
2. 用户在确认弹窗中了解「不含 MFA 密钥」等范围说明；
3. 读取白名单表 → 打包 JSON → 附件 Base64；
4. `EncryptionService.encrypt`（AES-256-GCM + PBKDF2）；
5. 写入应用私有目录 `zodiac_storage/backups/`，文件名 `ops_backup_<时间戳>.opsbak`；
6. 写入 `backup_records`（操作类型、格式版本、库版本、文件名、大小、SHA256、成功/失败）。

## 3. 恢复流程（合并，不覆盖）

1. 选择文件并 `inspect`：显示格式版本、应用版本、创建时间、记录数、附件数、SHA256；
2. 输入密码 `verify`：解密成功才算密码正确（AES-GCM 认证）；密码错误或文件被篡改直接拒绝；
3. 用户确认「合并恢复」；
4. **单个 SQLite 事务**内按外键顺序写入：主键已存在 → 跳过（计为 skipped），
   其余插入（冲突忽略），单行失败计入 failed 但不中断整体；
5. 事务提交后恢复附件：相对路径不存在时写入沙盒目录；
6. 调用 `TaskService.recoverOnStartup()`：补齐周期记录 + 重新对账系统通知 +
   广播任务变更，确保**不沿用旧设备的通知注册状态**；
7. 写入 `backup_records`（恢复结果），界面展示「已合并 N 条、跳过 M 条、失败 K 条、附件 L 个」。

失败处理：任务表事务抛错 → 整体回滚，不会留下半套数据；附件写入失败仅记录日志，不阻塞数据恢复。

## 4. 关键约定

- 默认**合并**恢复，永不整库覆盖；同一 ID 的本地数据优先。
- 恢复不会恢复 MFA 账号：普通备份中不存在相关表；恢复后需单独从验证器备份导入。
- 备份密码不写入数据库、不写入普通配置、不进入日志。
- 备份文件路径为相对沙盒路径，换机后路径不变，可直接导入。
- 附件引用通过 SHA256 去重，重复恢复不会产生多份实体文件。

## 5. 备份提醒（可选）

配置项 `backup.reminder_enabled`（默认关闭）与 `backup.reminder_interval_days`（默认 30）
已预留，当前版本不在启动时强制打扰用户，仅在设置页展示说明。

## 6. 测试覆盖

`test/backup_test.dart`：

- 导出 → 解密预览（表数量、总条数）；
- 合并恢复：仅导入缺失记录、已存在记录被跳过、本地独有记录保留；
- 密码错误不修改目标数据库；
- 恢复回调被触发（通知重注册）；
- 备份记录写入导出与恢复状态；
- 解密载荷中不包含 MFA 相关表，且文件中不出现明文业务数据。

`test/mfa_test.dart`（验证器备份）：

- 导出/恢复到全新环境、8 位 60 秒账号参数保持；
- 错误密码、篡改文件头均被拒绝；
- 重复导入按密钥去重跳过；
- 未解锁时禁止导出或恢复。
