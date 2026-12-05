# AI 助手（AI_ASSISTANT）

V3.2.0 把 AI 助手从底部 Tab 改为**全局悬浮入口**，并新增知识库工具与页面上下文感知。

## 1. 入口与交互

- 底部三个 Tab 变为：工作台 / 待办 / 知识库，AI 不再是 Tab。
- `AiFloatingOverlay` 叠加在主框架内容之上（`Stack`），不申请系统悬浮窗权限，
  不会显示在其他 App 之上。
- 按钮可拖动，位置保存为 0~1 相对比例（`ai.floating_position_x/y`），
  拖动结束后可吸附到左右边缘；限制在安全区域内，避免遮挡底部导航。
- 点击展开约 75% 屏高的面板（`ai.panel_height_ratio`，可上下拖动调整 0.4~1.0），
  点击遮罩或「收起」关闭；关闭后会话状态保留。
- 面板内提供：新对话、历史会话、全屏聊天、AI 设置、停止生成、消息重试、
  业务确认卡片、回答「存为知识」。
- 敏感页面（MFA、密码、二维码、JWT、AI 配置）自动隐藏入口且不注入上下文。

## 2. 页面上下文

`_contextNote()` 只提取**业务对象 ID**，由本地工具按需取数：

| 页面 | 注入内容 | 建议工具 |
| --- | --- | --- |
| 任务详情 `/task/:id` | 执行记录 ID | `get_task_details` |
| 资产详情 `/assets/:id` | 资产 ID | 资产/任务查询工具 |
| 知识详情 `/knowledge/doc/:id` | 文档 ID | `get_knowledge_document`（未授权会失败） |

上下文以追加段落形式拼进 system prompt，并明确要求：
「如需读取对象内容必须调用本地查询工具；查不到时必须如实说明」。
MFA 相关页面不注入任何上下文。

## 3. 工具清单

### 任务与资产（V2/V3 已有）

- 查询：`get_current_datetime`、`get_today_tasks`、`get_tasks_by_date`、
  `get_tasks_by_date_range`、`get_overdue_tasks`、`get_pending_tasks`、
  `search_tasks`、`get_task_statistics`、`get_planned_recurring_tasks`、
  `get_task_details`、`get_task_categories`、`get_category_details`、
  `get_category_default_reminder`
- 写入预览：`prepare_create_task`、`prepare_update_task`、`prepare_delete_task`、
  `prepare_complete_task`、`prepare_snooze_task`、`prepare_create_next_task`、
  `prepare_complete_and_create_next_task`、`prepare_batch_create_tasks`、
  `prepare_batch_delete_tasks`

### 知识库（V3.2.0 新增）

查询：`get_knowledge_categories`、`search_knowledge`、`get_knowledge_document`、
`get_related_knowledge`、`get_asset_related_knowledge`、`get_task_related_knowledge`

写入预览：`prepare_create_knowledge`、`prepare_update_knowledge`、
`prepare_delete_knowledge`、`prepare_create_task_from_knowledge`、
`prepare_link_knowledge_to_asset`、`prepare_link_knowledge_to_task`

**没有**任何 MFA、安全存储、API Key 相关工具。

## 4. 写入流程

```text
用户提出需求
   ↓
模型调用 prepare_*（本地校验 + 生成结构化计划）
   ↓
ai_task_operations（pending_confirmation，30 分钟有效）
   ↓
界面渲染 AiOperationCard（内容来自本地 payload，不解析模型文本）
   ↓
用户点击「确认」
   ↓
AiOperationExecutor 调用本地业务服务（TaskService / KnowledgeDocumentService / 关联 DAO）
   ↓
同一事务或补偿流程；结果写回 result_payload
```

约束：

- 模型不能生成 SQL，不能直接调用 DAO；
- 知识更新会校验 `base_revision`，冲突时拒绝执行；
- 知识修改生成新的历史版本；
- 「从知识创建任务」会同时建立 `knowledge_task_relations`；
- 执行后广播任务变更，列表重新查询 SQLite。

## 5. 安全隔离

- 知识检索在**数据库查询层**就过滤 `ai_access_enabled = 1`、未归档、未删除；
- `AiKnowledgeQueryService.document()` 对未授权文档直接抛异常；
- 单次检索条数 ≤ 20、单篇正文 ≤ 4000 字符；
- 草稿永不参与检索；
- OCR 文本若含 `otpauth://` 或 `secret=...totp` 会被屏蔽后再发送；
- 敏感工具页面不注入上下文、不显示入口；
- 系统提示词只是最后一道补充，真正的边界在本地服务与数据模型。

## 6. 会话数据

- `chat_sessions` 新增 `session_type`、`context_type`、`context_id`、
  `is_pinned`、`is_archived`、`last_message_at`；
- `chat_messages` 新增 `message_type`、`metadata_json`、`input_tokens`、
  `output_tokens`、`finish_reason`、`error_code`；
- Token 只记录服务端返回的真实 usage，未返回时保持 `NULL`，不做估算；
- 普通业务备份包含聊天记录，仓库迁移后仍可继续历史会话。

## 7. 已知限制

- 悬浮入口为 App 内实现，无法在其他应用之上显示（符合安全要求）。
- 页面上下文当前只覆盖任务详情、资产详情、知识详情三类；
  列表页只提供快捷提问，不自动携带筛选条件。
- AI 仍不支持批量修改知识文档（批量能力目前仅在任务侧）。
