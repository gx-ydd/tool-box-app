# AGENTS.md（AI 模块专用）

> 全局规则见根目录 `AGENTS.md`。

## 出站唯一出口

所有远程请求必须经 `OpenAiClient`（内部 `AiOutboundGuard`）。
新增任何 `Dio` 实例、直连 baseUrl、或"临时绕过"都会使凭证泄露防护失效。
`test/architecture_guard_test.dart` 与代码评审双重把关。

## 写操作只能走计划

```text
prepare_* → ai_task_operations → 用户确认 → AiOperationExecutor
```

- 执行前必须校验 `target_updated_at` / `target_task_updated_at`，缺快照即拒绝；
- 批量操作单事务，校验在事务外完成；
- 不得在 handler 里写 SQL、直接操作 MFA、或复制任务业务规则。

## 工具注册

- 只允许在 `AiToolRegistry` 显式注册；
- 新工具必须写清：名称、说明、参数 Schema、读写类型、是否需确认；
- 禁止通用 SQL/反射/ServiceLocator 型工具；
- 禁止注册 MFA 密钥或验证码读取工具。

## 上下文

- 历史最多 20 条已完成消息；
- 页面上下文只传业务对象 ID，不传正文；
- OCR 资产分析使用独立上下文，禁止混入聊天历史。

## Token 预算

统一用 `AiTokenBudgetService`；不要另写估算函数。
估算值必须标记 `estimated`，不得冒充真实 usage。

## 改代码后必跑

```bash
flutter test test/ai_assistant_test.dart test/ai_operation_guard_test.dart \
  test/ai_outbound_guard_test.dart test/openai_client_test.dart \
  test/asset_ai_parser_test.dart
```
