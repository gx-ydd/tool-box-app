# 模块：AI 助手（AI_ASSISTANT）

## 目录

```text
features/ai_assistant/
├── data/
│   ├── models/          ai_config / ai_budget_config / chat_* / ai_task_operation
│   ├── dao/             chat_dao / ai_task_operation_dao
│   └── repositories/    ai_config_repository
├── domain/
│   ├── openai_client.dart       唯一出站客户端
│   ├── ai_chat_engine.dart      流式对话 + 工具循环
│   ├── chat_context_builder.dart 上下文组装
│   ├── ai_tool_registry.dart    工具白名单
│   ├── ai_prompts.dart          System Prompt
│   ├── local_task_query_service.dart
│   ├── knowledge/               AI 知识查询与写入校验
│   ├── token_budget/            Token 估算与分批预算
│   ├── operations/              操作执行（任务/知识/载荷解析）
│   └── services/                操作计划与执行门面
└── presentation/
    ├── pages/                   assistant_page / ai_settings_page
    ├── providers/               chat_providers / chat_state / chat_tool_labels / ai_panel_provider
    └── widgets/                 消息气泡、操作卡片
```

## 出站安全（红线）

1. **唯一出口** `OpenAiClient.complete`，内部调用 `AiOutboundGuard`。
2. 用户输入命中明确凭证（otpauth、MFA 密钥、API Key、Authorization、
   JWT、PEM 私钥、带上下文的动态验证码）→ **阻止发送**并提示移除。
3. 历史消息、System Prompt、业务数据、工具结果 → **脱敏后**发送。
4. API Key 只出现在 HTTP `Authorization` 头，不进消息体、日志、备份。
5. OCR 资产分析使用独立请求上下文，禁止混入聊天历史与任务工具定义。
6. 禁止新增绕过客户端的 Dio 请求（代码评审 + 架构测试双重约束）。

## 操作计划机制

```text
AI 调用 prepare_*  →  ai_task_operations（30 分钟有效，带版本快照）
        ↓ 用户点确认
AiTaskOperationService.claimForExecution（原子抢占）
        ↓
AiOperationExecutor → TaskOperationHandler / KnowledgeOperationHandler
        ↓
TaskService / KnowledgeDocumentService（复用业务规则 + 事务）
```

- 执行前校验 `target_updated_at` / `target_task_updated_at`，**缺快照即拒绝**；
- 批量操作单事务，事务外先完成全部校验；
- 通知在事务提交后由 `TaskNotificationCoordinator` 注册；
- 幂等：重复确认不会重复执行（计划状态 + 事务）。

## 工具注册

`AiToolRegistry` 采用**显式白名单**：

| 类型 | 示例 | 是否需确认 |
| --- | --- | --- |
| 查询 | `get_today_tasks`、`search_knowledge`、`get_asset_related_knowledge` | 否 |
| 写操作 | `prepare_create_task`、`prepare_batch_delete_tasks`、`prepare_create_knowledge` | 是 |

禁止反射式注册、禁止通用 SQL 工具、禁止注册 MFA 密钥读取工具。

## 上下文与历史

- `ChatContextBuilder.buildHistory`：只保留已完成/已停止消息，最多 20 条；
- `buildSystemPrompt`：时间、星期、时区、分类摘要 + 页面注入的业务对象 ID；
- 页面上下文只传 ID，模型需要正文时必须调工具。

## Token 预算

`AiTokenBudgetService`（`domain/token_budget/`）统一估算与分批：
估算值标记 `estimated = true`，不按模型名猜测容量，超限给出可操作错误。

## 悬浮助手

- 全局唯一宿主 `app/shell/ai_floating_overlay.dart`；
- 开合唯一事实来源 `aiPanelOpenProvider`；
- 敏感页面用 `SensitiveArea` 隐藏入口且不注入上下文；
- 面板/遮罩常驻树（`Offstage`），不能条件插入（Riverpod 流式期间会崩）。

## 测试

`test/ai_assistant_test.dart`、`test/ai_operation_guard_test.dart`、
`test/ai_outbound_guard_test.dart`、`test/openai_client_test.dart`、
`test/ai_token_budget_test.dart`、`test/refactor_structure_test.dart`
