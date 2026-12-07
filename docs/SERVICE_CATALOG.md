# Service 索引

> 新增 Service 前请先在本表搜索是否已存在同类能力。
> 「是否敏感」为「是」的 Service 不得被 AI 工具直接调用。

## 任务与通知

| 类名 | 路径 | 职责 | 对外接口 | 依赖 | 事务 | 敏感 |
| --- | --- | --- | --- | --- | --- | --- |
| `TaskService` | `features/tasks/domain/services/task_service.dart` | 任务业务**唯一门面**，协调下面 4 个内部服务 | `createTask`/`updateTask`/`deleteTask`/`stopRepeat`/`completeInstance`/`snoozeInstance`/`rescheduleInstance`/`cancelInstance`/`rollForward`/`recoverOnStartup` | 数据库、DAO、`RecurrenceService`、`ReminderScheduler`、`NotificationReconcileService`、`TaskCategoryService` | 是 | 否 |
| `TaskDefinitionService` | 同目录 `task_definition_service.dart` | 任务定义增删改、停止重复、按新计划重排未完成记录 | 内部使用 | DAO、`TaskOccurrenceService`、`TaskNotificationCoordinator` | 是 | 否 |
| `TaskExecutionService` | 同目录 `task_execution_service.dart` | 单次记录完成/延迟/改期/取消（幂等） | 内部使用 | DAO、`TaskOccurrenceService`、协调器 | 是 | 否 |
| `TaskOccurrenceService` | 同目录 `task_occurrence_service.dart` | 未来 30 天窗口内周期记录滚动补齐（幂等） | `rollForward`、`buildInstance` | `RecurrenceService`、分类服务、协调器 | 否（单条 insert） | 否 |
| `TaskNotificationCoordinator` | 同目录 `task_notification_coordinator.dart` | 事务提交后统一注册/取消/改期通知 | `schedule`/`cancel`/`cancelAll`/`reschedule` | `ReminderScheduler` | 否 | 否 |
| `TaskRules` | 同目录 `task_rules.dart` | 标题/描述/时间/周期/到期校验（纯函数） | 静态方法 | 无 | 否 | 否 |
| `TaskGenerationService` | 同目录 `task_generation_service.dart` | 「生成下次待办」与「完成并生成」 | `preview`/`generate`/`chainOf` | 数据库、DAO、提醒策略 | 是 | 否 |
| `RecurrenceService` | 同目录 `recurrence_service.dart` | 纯日期计算（日/周/月/年、月末、闰年） | `nextOccurrence` | 无 | 否 | 否 |
| `ReminderStrategyService` | 同目录 `reminder_strategy_service.dart` | 分类默认提醒策略 → 具体时间 | `resolve` | 时区 | 否 | 否 |
| `TaskGroupingService` | 同目录 `task_grouping_service.dart` | 待处理页按自然日分组 | `group` | 无 | 否 | 否 |
| `TaskCategoryService` | 同目录 `task_category_service.dart` | 分类查询/启用校验/默认策略 | `requireEnabled`/`nameOf`/`find` | `TaskCategoryDao` | 否 | 否 |
| `NotificationService` | `core/services/notification_service.dart` | **唯一**原生通知入口（调度/取消/权限/回调/测试通知） | `schedule`/`cancel`/`permissionStatus`/`pendingNotifications` | 插件、时区 | 否 | 否 |
| `ReminderScheduler` | `features/tasks/domain/services/reminder_scheduler.dart` | 单条执行记录 ↔ 系统通知投影，结果写回 `notification_status` | `scheduleFor`/`cancelFor` | DAO、`NotificationService` | 否 | 否 |
| `NotificationReconcileService` | 同目录 `notification_reconcile_service.dart` | 启动/回前台/手动刷新对账：补注册、清残留、逾期标记 | `reconcile` | DAO、调度器、`NotificationService` | 否 | 否 |

## 资产与 OCR

| 类名 | 路径 | 职责 | 事务 | 敏感 |
| --- | --- | --- | --- | --- |
| `AssetRecognitionService` | `features/assets/domain/services/asset_recognition_service.dart` | 串联本地 OCR → 本地解析 → AI 解析 | 否 | 否 |
| `AssetAiParser` | 同目录 `asset_ai_parser.dart` | 优化 → 本地提取 → 分批 → 证据校验 → 合并 | 否 | 否 |
| `AssetAiBatchProcessor` | 同目录 `asset_ai_batch_processor.dart` | 按 Token 预算分批、超限递归拆分、限流退避、取消 | 否 | 否 |
| `AssetEvidenceValidator` | 同目录 `asset_evidence_validator.dart` | AI 字段必须能在原文中找到才算有效 | 否 | 否 |
| `AssetImportService` | 同目录 `asset_import_service.dart` | 用户确认后批量写入资产与批次 | 是 | 否 |
| `AssetTaskLinkService` | 同目录 `asset_task_link_service.dart` | 资产 ↔ 任务关联、续费提醒任务 | 是（经 `TaskService`） | 否 |
| `OcrService` | `core/services/ocr_service.dart` | ML Kit 中文离线文字识别与引擎生命周期 | 否 | 否 |
| `OcrDataOptimizer` | `features/assets/domain/services/ocr_data_optimizer.dart` | 完整 OCR → 紧凑 TSV（去坐标） | 否 | 否 |

## MFA

| 类名 | 路径 | 职责 | 敏感 |
| --- | --- | --- | --- |
| `MfaAccountService` | `features/authenticator/domain/services/mfa_account_service.dart` | 账号增删改、分类、收藏、排序、密钥替换协调 | 是 |
| `MfaSecretStore` | 同目录 `mfa_secret_store.dart` | **唯一**明文密钥入口，按 `secret_ref` 寻址，强制校验解锁会话 | 是 |
| `MfaLockService` | 同目录 `mfa_lock_service.dart` | 解锁会话、空闲/后台锁定、`sessionGeneration` | 是 |
| `TotpService` | 同目录 `totp_service.dart` | RFC 6238 纯计算，无 IO | 是 |
| `MfaBackupService` | 同目录 `mfa_backup_service.dart` | 加密导出/导入 MFA 数据（独立于业务备份） | 是 |

## 知识库

| 类名 | 路径 | 职责 |
| --- | --- | --- |
| `KnowledgeDocumentService` | `features/knowledge_base/domain/services/knowledge_document_service.dart` | 文档**唯一**保存入口：校验、标签、revision、历史版本、附件、索引 |
| `KnowledgeCategoryService` | 同目录 `knowledge_category_service.dart` | 分类树、移动、循环引用校验、删除影响分析 |
| `KnowledgeSearchService` | 同目录 `knowledge_search_service.dart` | FTS + 关联检索（软删除过滤） |
| `KnowledgeAttachmentService` | 同目录 `knowledge_attachment_service.dart` | 附件写入/校验/清理 |
| `KnowledgeShortcutService` | 同目录 `knowledge_shortcut_service.dart` | 首页常用分类（只存分类 ID） |

## AI

| 类名 | 路径 | 职责 |
| --- | --- | --- |
| `OpenAiClient` | `features/ai_assistant/domain/openai_client.dart` | **唯一**出站 HTTP 客户端（普通/流式），内部强制 `AiOutboundGuard` |
| `AiChatEngine` | 同目录 `ai_chat_engine.dart` | 流式对话 + 工具调用循环 |
| `ChatContextBuilder` | 同目录 `chat_context_builder.dart` | System Prompt / 分类摘要 / 历史范围（纯函数为主） |
| `AiToolRegistry` | 同目录 `ai_tool_registry.dart` | 显式白名单工具定义与分发 |
| `AiOperationExecutor` | 同目录 `services/ai_operation_executor.dart` | 已确认计划的分发门面 |
| `TaskOperationHandler` | 同目录 `operations/task_operation_handler.dart` | 任务类操作（复用 `TaskService`） |
| `KnowledgeOperationHandler` | 同目录 `operations/knowledge_operation_handler.dart` | 知识类操作（复用 `KnowledgeDocumentService`） |
| `AiOperationPayload` | 同目录 `operations/ai_operation_payload.dart` | payload 解析 + 版本快照校验 |
| `AiTaskOperationService` | 同目录 `services/ai_task_operation_service.dart` | 计划持久化、确认、过期、抢占执行 |
| `AiTokenBudgetService` | 同目录 `token_budget/ai_token_budget_service.dart` | Token 估算与分批预算 |

## 基础设施

| 类名 | 路径 | 职责 |
| --- | --- | --- |
| `AppDatabase` | `core/database/app_database.dart` | 打开/关闭数据库（迁移与建表在子目录） |
| `MigrationRegistry` | `core/database/migrations/migration_registry.dart` | 版本 → 脚本登记与逐版本执行 |
| `LatestSchema` | `core/database/schema/latest_schema.dart` | 全新安装建表 |
| `EncryptionService` | `core/security/encryption_service.dart` | AES-256-GCM + PBKDF2 |
| `AiOutboundGuard` | `core/security/ai_outbound_guard.dart` | 出站内容凭证识别/脱敏/阻止 |
| `SensitiveDataGuard` | `core/security/sensitive_data_guard.dart` | 输入侧凭证识别 |
| `FileStorageService` | `core/services/file_storage_service.dart` | 应用私有目录与安全路径校验 |
| `TempFileService` | `core/services/temp_file_service.dart` | 临时图片与缓存清理 |
| `StorageUsageService` | `core/services/storage_usage_service.dart` | 存储占用统计与安全清理 |
| `BusinessBackupService` | `features/backup/domain/services/business_backup_service.dart` | 加密备份与合并恢复 |
| `StartupMaintenanceService` | `app/services/startup_maintenance_service.dart` | 启动清理临时文件与过期数据 |
