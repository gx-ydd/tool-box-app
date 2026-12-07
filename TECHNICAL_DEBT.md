# 技术债务登记

> 来源：`audit_v3.3.0/15_TECHNICAL_DEBT.md`（53 条，编号 P0/P1/P2/P3）、
> `V3.3.1_FIX_REPORT.md`（11 项 P0/P1）与 V3.3.2 重构过程新增项。
> **编号规则**：保留原审计编号，V3.3.2 新增项用 `TD-332-xx`。
> 状态：`open` / `in_progress` / `resolved` / `deferred` / `rejected` / `not_applicable`。

## 一、V3.3.0 P1（6 条）

| 编号 | 模块 | 问题 | 状态 | 处理方式 / 证据 |
| --- | --- | --- | --- | --- |
| P1-01 | 数据库 | 降级安装会删库 | **resolved**（V3.3.1） | 移除 `onDatabaseDowngradeDelete`，改为抛 `DatabaseVersionException`；`test/database_version_guard_test.dart` 5 例 |
| P1-02 | 发布 | debug 签名 + `com.example` 包名 | **deferred** | 需用户提供正式签名与 domain；改包名会导致老用户「变成新 App」，属产品决策，不在本次范围 |
| P1-03 | 发布 | iOS 无 Podfile，不可构建 | **deferred** | 需 macOS + Xcode + CocoaPods 环境；已在 `README`/`SECURITY` 标注「iOS 未验证」 |
| P1-04 | 资产 AI | `_extraSubResults` 跨批次共享 | **resolved**（V3.3.1） | 改为显式返回值；`test/ocr_batch_isolation_test.dart` 覆盖并发/取消/重试 |
| P1-05 | 备份 | 表清单漏 `knowledge_category_favorites` | **resolved**（V3.3.1） | `BusinessBackupPolicy.businessTables` 已包含；策略完整性测试兜底 |
| P1-06 | 数据库 | 缺迁移脚本静默跳过 | **resolved**（V3.3.1） | 改为抛错并回滚；`MigrationRegistry.run` 保留该行为 |

## 二、V3.3.0 P2（27 条）

| 编号 | 模块 | 问题 | 状态 | 处理方式 / 证据 |
| --- | --- | --- | --- | --- |
| P2-01 | 数据库 | `tasks.category_id` 无外键 | **deferred** | 需重建表；当前由 `TaskCategoryService` 保证分类存在，软删除不产生悬空读取 |
| P2-02 | 数据库 | `asset_task_links.task_id` 无外键 | **deferred** | 同 P2-01；任务为软删除，历史关联保留属预期 |
| P2-03 | 架构 | `app_providers.dart` 771 行/93 Provider | **resolved**（V3.3.2） | 拆为 10 个模块文件 + 36 行聚合导出；最大文件 151 行 |
| P2-04 | AI | `chat_providers.dart` 633 行职责混杂 | **resolved**（V3.3.2，部分） | 抽出 `ChatState`、`ChatContextBuilder`（Prompt/历史/标题）、`chatToolLabel`；Notifier 由 633 → 约 380 行，剩余部分为会话生命周期与流式协调，属单一职责 |
| P2-05 | AI | 只校验实例版本不校验定义版本 | **resolved**（V3.3.1） | 增加 `target_task_updated_at` 双重校验；缺快照即拒绝（`ai_operation_payload.dart`） |
| P2-06 | 代码质量 | `dev_tools_pages.dart` 968 行 16 个类 | **resolved**（V3.3.2） | 拆为 8 个工具目录；`network_tools`/`security_tools` 同步拆为 4 + 3 个；旧文件保留 ≤10 行聚合导出（`architecture_guard_test` 守卫） |
| P2-07 | 安全 | secure storage 未显式配置 AndroidOptions | **deferred** | 改配置会导致已存 API Key 读不到（需迁移或用户重录）；需单独版本 + 迁移方案 |
| P2-08 | AI | `aiTokenBudgetServiceProvider` 同步读配置 | **open** | 依赖 `shared_preferences` 已预热（`main()` 先 create 再注入），当前无实际错配证据；保留观察 |
| P2-09 | 文件 | 附件落盘与写库非原子 | **open** | 启动维护可清理孤儿；窗口期内 UI 可能显示不可打开附件 |
| P2-10 | 存储 | `chat_messages` 无上限/清理 | **open** | 需产品确认保留策略（建议保留最近 N 天） |
| P2-11 | 存储 | `ai_task_operations` 只标过期不删除 | **open** | 同上，建议 `expires_at < now-30d` 物理删除 |
| P2-12 | 数据模型 | `asset_renewal_records` 无写入路径 | **open** | 仅建表 + 备份遍历；`asset_renewal_records` 现状标 `read_only`，删除需重建表迁移 |
| P2-13 | MFA | 备份部分失败时跨存储可能不一致 | **open** | 注释与实现的差异已在 `V3.3.1` 记录；补偿删除需同时覆盖密钥与元数据 |
| P2-14 | AI | 历史按条数裁剪无 Token 预算 | **open** | 当前 20 条上限；长文档粘贴仍可能超限，建议按 `AiTokenBudgetService` 截断 |
| P2-15 | 备份 | 恢复前无「当前数据」安全网 | **open** | 合并模式不覆盖，但无法撤销新增；需产品确认是否自动临时备份 |
| P2-16 | 任务 | `(task_chain_id, generation_index)` 无唯一约束 | **deferred** | 需先验证历史数据是否已有重复 |
| P2-17 | 知识库 | `_syncFts` 未使用事务连接 | **open** | 已接受最终一致 + 启动可重建；后续可传入 `txn` |
| P2-18 | AI | 工具循环每轮重发完整会话 | **deferred** | 需按服务能力选择摘要或增量机制，改造成本中 |
| P2-19 | 资产 AI | 空正文按批重试，成本翻倍 | **open** | 建议整次识别仅 1 次全局重试 |
| P2-20 | 资产 AI | `computeBatchSize` 未扣 System Prompt | **resolved**（V3.3.1） | 已增加 `systemPromptTokens` 参数并扣减；`test/ai_token_budget_test.dart` |
| P2-21 | 安全 | `containsOtpCredential` 未被调用 | **resolved**（V3.3.1） | 统一出口 `AiOutboundGuard`；两个工具方法保留并被测试引用 |
| P2-22 | 安全 | MFA 页面未禁止截屏 | **resolved**（V3.3.1） | `ScreenProtectionService` + `SensitiveArea`；`test/screen_protection_test.dart` |
| P2-23 | 安全 | 数据库明文 | **rejected**（本版本） | 明确在 `SECURITY.md` 声明；SQLCipher 全库迁移属 V3.3.3+ 专项 |
| P2-24 | 安全 | 未声明 `allowBackup=false` | **resolved**（V3.3.1） | Manifest 已加 `allowBackup=false` + `backup_rules`/`dataExtractionRules` |
| P2-25 | 安全 | iOS 缺 `NSFaceIDUsageDescription` | **resolved**（V3.3.1） | `Info.plist` 已补 |
| P2-26 | 稳定性 | 无全局异常钩子 | **resolved**（V3.3.1） | `main.dart` 注册 `FlutterError.onError` + `PlatformDispatcher.onError`，日志脱敏 |
| P2-27 | 性能 | 图片/加密/备份在主 isolate | **deferred** | 需真实低端机性能数据支撑，列入 V3.3.3 性能专项 |

## 三、V3.3.0 P3（与本版本相关部分）

| 编号 | 问题 | 状态 | 说明 |
| --- | --- | --- | --- |
| P3-01 | `RoutePath.securitySettings` 无对应路由 | **reserved** | 被 `SensitiveDataGuard` 作为「敏感路由」标记使用，保留 |
| P3-02 | 文档漂移 | **resolved**（V3.3.2） | `AGENTS.md`/`README`/`CHANGELOG`/`docs/` 已按真实代码重写 |
| P3-03 | `features/home` 目录名与内容不符 | **deferred** | 移动会触发大量 import 变更，收益低 |
| P3-04 | `BackupRecordDao` 定义在 service 文件 | **resolved**（V3.3.2） | 移至 `features/backup/data/dao/`；service 保留兼容导出 |
| P3-05 | `task_instances.notification_state` 遗留列 | **deferred** | 只读兜底，删除需重建表 |
| P3-06 | 工具排序来源不唯一 | **open** | 当前以 `tool_favorites.sort_order` 为准，`tool_module_preferences` 排序未被读取 |

## 四、V3.3.2 新增/新发现

| 编号 | 模块 | 问题 | 状态 | 处理方式 |
| --- | --- | --- | --- | --- |
| TD-332-01 | AI | `AiTokenBudgetService` 位于 `features/assets`，AI 模块反向依赖资产 | **resolved** | 移至 `features/ai_assistant/domain/token_budget/`；`asset_ai_budget.dart` 保留兼容导出 |
| TD-332-02 | 数据库 | `app_database.dart` 694 行混合 DDL/迁移 | **resolved** | 拆为 `schema/latest_schema.dart`、`schema/asset_schema.dart`、`migrations/migration_v2..v7.dart`、`migration_registry.dart`；主文件 94 行 |
| TD-332-03 | 备份 | `business_backup_service.dart` 1202 行混合模型/DAO/策略 | **resolved** | 拆出 3 个模型 + DAO + 策略清单；service 约 880 行（导出/恢复/校验流程本身不可再拆） |
| TD-332-04 | 工作台 | `FeatureTile` 组件定义但从未使用 | **resolved** | 删除；工作页有独立实现 |
| TD-332-05 | AI | `ai_text_client.dart` 遗留抽象，仅测试假实现引用 | **resolved** | 删除文件并清理 `test/helpers/asset_test_env.dart` 中的 `FakeAiTextClient`/`legacyAiClient`（所有用例均未使用该参数） |
| TD-332-06 | 工具 | `prettyJson` 定义在工具页面尾部且无调用 | **resolved** | 移入 `core/utils/json_utils.dart`，供结构化字段展示复用 |
| TD-332-07 | 工程 | 缺少架构边界自动检查 | **resolved** | 新增 `test/architecture_guard_test.dart`（8 例：分层、页面直连 DB、AI→MFA、密钥 Provider 导出、迁移完整性、工具拆分） |
| TD-332-08 | 工程 | 缺少面向 AI 的规范与索引 | **resolved** | `AGENTS.md`（19 条）+ `docs/MODULE_INDEX.md`、`SERVICE_CATALOG`、`PROVIDER_CATALOG`、`ROUTE_CATALOG`、`BUSINESS_RULES`、`FEATURE_DEVELOPMENT_GUIDE`、`docs/modules/*`、4 个模块级 `AGENTS.md` |
| TD-332-09 | 任务 | `TaskService` 772 行承担全部任务职责 | **resolved** | 门面 + `TaskDefinitionService`/`TaskExecutionService`/`TaskOccurrenceService`/`TaskNotificationCoordinator`/`TaskRules`，公开 API 不变 |
| TD-332-10 | AI | `AiOperationExecutor` 778 行 | **resolved** | 分发门面（约 105 行）+ `TaskOperationHandler` + `KnowledgeOperationHandler` + `AiOperationPayload` |
| TD-332-11 | 任务 | 通知调用散落在各业务方法 | **resolved** | 统一 `TaskNotificationCoordinator`；AI 批量路径同样使用 |
| TD-332-12 | 知识库 | `knowledge_edit_page.dart`（704 行）、`knowledge_document_service.dart`（604 行）偏大 | **deferred** | 职责相对单一（编辑表单 / 保存流程），拆分收益低于风险，列入后续 |
| TD-332-13 | 任务 | `task_edit_page.dart` 790 行 | **deferred** | 同上；先补行为测试再拆 |
| TD-332-14 | 资产 | `asset_ai_batch_processor.dart` 739 行 | **deferred** | 分批与恢复逻辑强耦合，拆分需先重构 `_processWithRecovery` |
| TD-332-15 | MFA | `mfa_account_service.dart` 637 行 | **deferred** | 含密钥替换四阶段，拆分需高审查成本 |
| TD-332-16 | 工程 | 无 CI、无集成测试、无策略化覆盖率门禁 | **deferred** | 任务文档明确留待 V3.3.3 |
| TD-332-17 | 环境 | 本机无法完成 Android/iOS 构建验证 | **not_applicable** | Flutter SDK 缓存写入受限、无 Xcode；构建需在完整环境执行 |

## 五、统计

| 状态 | 数量（P1 + P2 合计） |
| --- | --- |
| resolved | 16 |
| open | 9 |
| deferred | 7 |
| rejected / reserved | 2 |
| 新增 TD-332 | 17（14 resolved / 2 deferred / 1 n/a） |

> 未处理项均保留编号与原因，不删除、不合并、不重新编号。
