# 模块索引

> 以 V3.3.2 重构后的真实源码为准。新增模块时请同步更新本表，
> 否则后续 AI 修改会找不到入口（见根目录 `AGENTS.md` 第 6 条）。

## 目录结构总览

```text
lib/
├── main.dart                     应用入口（初始化 + ProviderScope 注入）
├── app/
│   ├── app.dart                  MaterialApp + 主题 + 路由
│   ├── router/                   路由表、路径常量、Tab 定义
│   ├── shell/                    AI 悬浮助手（全局唯一宿主）
│   ├── presentation/             主壳页面、通知协调器
│   ├── providers/                依赖装配（按模块拆分，统一导出）
│   ├── services/                 启动维护（缓存清理等）
│   └── theme/                    主题与间距
├── core/                         跨模块基础设施（不依赖业务页面）
│   ├── database/                 打开/迁移/最新 schema/资产表 DDL
│   ├── network/                  （暂无独立网络层，AI 走 OpenAiClient）
│   ├── security/                 加密、脱敏、出站守卫、敏感区、生物识别
│   ├── services/                 通知、存储、文件、OCR、二维码、图片
│   ├── registry/                 工作台模块注册表
│   ├── utils/                    日期、ID、日志、校验、JSON 等
│   └── widgets/                  通用弹窗与状态组件
└── features/                     业务模块
```

## 业务模块

| 模块 | 入口目录 | 主要服务 | 主要 Provider 文件 | 数据表 | 测试 |
| --- | --- | --- | --- | --- | --- |
| 待办 / 任务 | `lib/features/tasks` | `TaskService`（门面）、`TaskDefinitionService`、`TaskExecutionService`、`TaskOccurrenceService`、`TaskGenerationService`、`TaskCategoryService` | `app/providers/task_providers.dart` | `tasks`、`task_instances`、`task_action_logs`、`task_categories` | `test/task_service_test.dart`、`test/task_generation_test.dart`、`test/recurrence_service_test.dart` |
| 通知 | `lib/features/tasks/domain/services` + `lib/core/services` | `NotificationService`、`ReminderScheduler`、`NotificationReconcileService` | `app/providers/notification_providers.dart` | `task_instances.notification_*` | `test/notification_reconcile_test.dart` |
| 工作台 | `lib/features/workspace` | `WorkspaceShortcutService`、`ToolPreferenceService` | `app/providers/workspace_providers.dart` | `tool_favorites`、`tool_module_preferences`、`tool_usage_stats` | `test/workspace_shortcuts_test.dart` |
| 工具箱 | `lib/features/toolbox` | `DevTextTools`、`CronExpression`、`JwtDecoder`、`PasswordGenerator`、`DnsResolver`、`NetworkProbeService` | `app/providers/toolbox_providers.dart` | 无（检测记录见 SSL） | `test/toolbox_test.dart` |
| SSL 检测 | `lib/features/ssl_checker` | `SslCheckerService`、`SslAssetService`、`X509DerParser` | `app/providers/toolbox_providers.dart` | `ssl_check_records`、`network_check_records` | `test/toolbox_test.dart` |
| IT 资产 | `lib/features/assets` | `AssetRecognitionService`、`AssetAiParser`、`AssetImportService`、`AssetTaskLinkService` | `app/providers/asset_providers.dart` | `assets`、`asset_import_batches`、`asset_task_links`、`asset_renewal_records` | `test/asset_import_test.dart`、`test/asset_ai_parser_test.dart` |
| OCR 识别 | `lib/core/services/ocr_service.dart` + `lib/features/assets/domain/services` | `OcrService`、`OcrLayoutParser`、`OcrDataOptimizer`、`AssetLocalParser`、`AssetAiBatchProcessor` | `app/providers/asset_providers.dart` | 不落库（草稿在内存） | `test/ocr_layout_parser_test.dart`、`test/ocr_data_optimizer_test.dart`、`test/ocr_batch_isolation_test.dart` |
| MFA 验证器 | `lib/features/authenticator` | `MfaAccountService`、`MfaSecretStore`、`MfaLockService`、`TotpService`、`MfaBackupService` | `app/providers/mfa_providers.dart` | `mfa_accounts`、`mfa_categories`、`asset_mfa_relations` | `test/mfa_test.dart`、`test/mfa_lock_guard_test.dart`、`test/mfa_secret_replace_test.dart`、`test/totp_test.dart` |
| 知识库 | `lib/features/knowledge_base` | `KnowledgeDocumentService`、`KnowledgeCategoryService`、`KnowledgeSearchService`、`KnowledgeAttachmentService`、`KnowledgeShortcutService` | `app/providers/knowledge_providers.dart` | `knowledge_*`（11 张表） | `test/knowledge_base_test.dart`、`test/knowledge_shortcuts_test.dart` |
| AI 助手 | `lib/features/ai_assistant` | `OpenAiClient`、`AiChatEngine`、`AiToolRegistry`、`AiOperationExecutor`、`AiTaskOperationService`、`ChatContextBuilder` | `app/providers/ai_providers.dart` | `chat_sessions`、`chat_messages`、`ai_task_operations` | `test/ai_assistant_test.dart`、`test/ai_operation_guard_test.dart`、`test/ai_outbound_guard_test.dart` |
| 备份 | `lib/features/backup` | `BusinessBackupService`、`BusinessBackupPolicy` | `app/providers/backup_providers.dart` | `backup_records` | `test/backup_test.dart`、`test/business_backup_restore_test.dart` |
| 设置 | `lib/features/settings` | `AppSettingsService`、`SystemSettingsService`、`StorageUsageService` | `app/providers/core_providers.dart` | 无（`shared_preferences`） | `test/storage_optimization_test.dart` |

## 关键文档

| 文档 | 内容 |
| --- | --- |
| `docs/BUSINESS_RULES.md` | 跨模块业务规则（任务/资产/知识/AI/通知） |
| `docs/SERVICE_CATALOG.md` | 全部业务 Service 与依赖 |
| `docs/PROVIDER_CATALOG.md` | Provider 清单与生命周期 |
| `docs/ROUTE_CATALOG.md` | 路由表、参数与敏感标记 |
| `docs/FEATURE_DEVELOPMENT_GUIDE.md` | 新增工具/页面/表/迁移的步骤 |
| `docs/modules/*.md` | 单模块职责与约束 |
| `TECHNICAL_DEBT.md` | 债务状态与来源审计编号 |
