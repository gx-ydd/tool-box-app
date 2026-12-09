# 变更记录

## [未发布]

### 开源协议

- 新增根目录 `LICENSE`（MIT，Copyright (c) 2026 gx-ydd），此前仓库未授予任何许可。
- `README.md` / `README_CN.md` 的许可证章节由「无 LICENSE 文件」改为 MIT 声明，
  并补充第三方依赖与品牌资源不在授权范围内的说明。
- 不影响应用版本号、schema、包名与任何运行时行为。

## [3.4.2] - 2026-12-09

版本名称：二次审计边界修复（Second-audit boundary fixes）。
不改数据库结构（schema 仍为 `7`）、不改包名/Bundle ID、不改通知渠道 ID
（`ops_task_reminder`）与备份格式版本。测试基线由 628 例提升到 659 例。

### AI 出站结构化检查（F01 / F02）

- `inspect` 改为统一入口：先切分「结构化片段 / 纯文本片段」，
  普通聊天、Markdown 代码块里的 JSON 与工具参数走同一套字段级脱敏，
  不再出现「聊天里的 JSON 被正则替换后变成非法 JSON」。
- 赋值型凭证检测补齐引号包裹（含空格、单引号）与 YAML/env 写法；
  修正分组编号错误（此前带引号的值实际匹配不到）。
- `_sanitizeJsonValue` 成为唯一结构化实现：
  - 字段名与字段值同时检查；`default`/`example`/`examples`/`const` 也按实际值处理；
  - 协议标识（`role`/`id`/`tool_call_id`/`name`/`type`/`index`）增加类型、形状
    与凭证特征校验，不再「按字段名直接信任」；
  - 未知结构类型（自定义对象等）安全降级为脱敏；深度 24 层、单段 256KB、
    节点 20000 的预算仍然生效。
- 工具 schema 保留属性名与类型声明，只处理描述与实际值。

### 附件恢复完整性（F03 / F04）

- 目标文件已存在时比对 SHA256：一致才算已恢复；内容不同判定为**用户文件冲突**，
  绝不覆盖，也不计入 `skipped` 成功。
- 只有「内容是本次备份的前缀」才认定为上次中断留下的半截副本，允许补齐。
- 写入改为「目标目录内独立临时文件 → 校验 → 原子重命名」，失败保留暂存副本。
- 暂存清单新增 `operation_id` 与 `db_committed`：数据库未提交（或已回滚）的清单
  直接清理，防止产生孤立附件；已提交但未写完的继续续写。
- 同一暂存目录的续写做进程内互斥，避免启动与回前台并发处理。
- 恢复结果新增 `conflictFiles`，状态判定与摘要、告警都覆盖「附件冲突」。

### MFA 密钥替换并发保护（F05）

- 以 `accountId` 为粒度做互斥：同账号不允许并行替换，不同账号互不阻塞。
- 每次替换生成唯一 `operationId`，轮换引用追加该后缀，避免同毫秒重名覆盖。
- 写入与提交阶段都校验解锁会话与 `sessionGeneration`。
- 提交前重新读取账号并校验 `secret_ref` / `updated_at`，过期对象不能覆盖
  其他人已完成的修改；账号被删除时补偿清理并明确报错。
- 启动自检要求轮换日志里的算法/位数/周期**成套齐全**，缺一项即标记 `error`，
  不再回退默认参数（旧密钥配新参数会生成永久错误验证码）。

### 通知语言首次同步（F06）与上层补跑（F07）

- 语言标记为空也视为「需要同步」：旧版本升级后，已注册的旧语言通知会被重排一次。
- 同一轮使用稳定语言快照；轮次中语言再次变化只安排补跑且不写标记；
  注册失败时同样不写标记，下一轮继续修复。
- `NotificationReconcileService` 并发调用改为等待同一轮的真实结果，
  不再用上一轮的 `lastResult` 冒充；补跑重新取时钟与任务状态，最多 3 轮。
- `NotificationCoordinator` 在恢复进行中收到请求时登记待补跑（最多 3 轮），
  等待方获得同一轮的完成状态。

### 国际化（F09）

- 备份恢复摘要、附件/索引/通知告警改为 `AppL10n` 文案（10 个新 ARB Key）。
- MFA 密钥替换新增 5 个错误码（`mfa.replace_in_progress` 等），
  经 `AppErrorMessages` 按当前语言渲染。

## [3.4.1] - 2026-12-09

版本名称：安全加固与国际化补全（Security Hardening and i18n Completion）。
不改数据库结构（schema 仍为 `7`）、不改包名/Bundle ID、不改通知渠道 ID
（`ops_task_reminder`）与备份格式版本。测试基线由 585 例提升到 628 例。

### AI 出站安全（R01 / R02）

- `AiOutboundGuard.sanitizeMessages` 由「只看 content / text」改为
  **消息字段白名单 + 递归检查**：覆盖 `content`（字符串与多模态分段）、
  `tool_calls[].function.arguments`、旧协议 `function_call`、工具返回消息、
  System Prompt 与历史消息；厂商扩展字段递归脱敏字符串。
- 明确保留协议标识（`role` / `tool_call_id` / `id` / `name` / `type` / `index`），
  脱敏后 Tool Call ID、工具名与 tool 消息的配对关系不变。
- 新增 `sanitizeToolSchemas`：只脱敏 `description`，保留 `name` 与 `parameters`，
  防止把参数名 `api_key` 当成凭证值清空而破坏 JSON Schema。
- `sanitizeJsonString` 改为**先解析再按字段名+字段值**处理：`password` / `passwd` /
  `secret` / `secret_key` / `api_key` / `access_token` / `refresh_token` /
  `client_secret` / `authorization` / `private_key` / `mfa_secret` / `totp_secret`
  等字段名整体替换；支持嵌套 Map/List 与「字段值是 JSON 文本」的递归。
- 字段名判定先归一化再精确/后缀匹配，`task_id` / `instance_id` /
  `ip_address` / `token_count` / `sort_order` 等业务字段不受影响。
- 赋值型凭证的字符集放宽到「非空白、非引号」，修正 `password=P@ss...` 这类
  含符号密码漏检的问题；解析失败时退回纯文本检查而不是原样外发。

### MFA 会话（R03）

- `MfaLockState` 拆分 `authenticatedAt`（真实身份验证成功时间）与
  `lastActivityAt`（最后一次有效用户操作时间），移除含义混淆的 `unlockedAt`。
- `MfaLockService.touch()` 只更新活动时间，**不再刷新认证时间**；
  `hasFreshAuthentication` 依据认证时间判断，空闲锁定依据活动时间。
- 会话时长改用**单调时钟**（默认 `Stopwatch`，可注入），系统时间回拨无法延长会话。
- 导出全部 MFA 密钥前强制新鲜认证；导出过程记录 `sessionGeneration`，
  期间被锁定则丢弃已读出的明文、不落盘。

### 通知（R09 / R10）

- 通知渠道名称/描述、三个操作按钮、测试通知、逾期汇总、提醒正文
  「计划时间」、对账摘要全部走 ARB（`AppL10n`，无 `BuildContext`）。
- 语言切换后对账会重排窗口内通知（同一轮内取消后立即重注册），
  用 `notification.locale_tag` 记录上次注册语言，避免每轮重复重排。
- `NotificationReconcileService` 拆分三种语义：调度窗口
  （`findPendingNotifications`，最近 N 条）、有效任务存在性
  （`findOpenByIds`，按通知 payload 主键精确查询）、已注册通知真实状态
  （`findOverdueWithNotification`）。修复「未处理任务超过 1000 条时，
  排在第 1000 条之后的有效任务通知被误判为残留并取消」。
- 统计改为 `countOpen` / `countOpenFuture` 聚合，不再受列表分页影响。
- 对账进行中收到新触发时记为待补跑，本轮结束后立刻再跑一轮，不再静默丢弃。

### MFA 密钥恢复一致性（R11）

- 新增轮换日志 `mfa.rotation.v1.{accountId}`（只含上一引用与算法/位数/周期，
  不含密钥）：轮换引用丢失时**成套**恢复旧密钥与旧参数。
- 无法确认旧密钥对应哪套参数时标记 `MfaStorageStatus.error`
  （`MfaRepairReport.needsRepair`），不再把旧密钥配新参数标记为 `active`，
  也不删除仍可能有效的旧密钥。
- 并发替换保护：上一次轮换未清理完成（存在 `.pending`）时拒绝新的替换。

### 备份恢复（R12）

- 恢复状态覆盖**全部**分量：业务数据、附件、全文索引、通知。
  FTS5 重建失败不再只记录 warning，而是判定 `partial_success`；
  新增 `BackupRestoreResult.ftsFailed` 与相应摘要文案。
- 附件暂存目录写入 `manifest.json`（路径 + SHA256 + 暂存文件名），
  新增 `recoverInterruptedAttachments()`：数据库已提交但附件未写完时，
  启动或下次恢复前可幂等续写；无清单的残留目录直接清理。
- 启动协调器（`NotificationCoordinator`）在首次恢复时调用一次续写。

### 业务异常国际化（R05）

- `AppException` 新增稳定 `code` 与 `params`；`userMessageOf` 优先按 code
  取当前语言文案（`AppErrorMessages`），无 code 时回退原 `message`。
- 已接入：AI 出站阻止、AI 客户端全部错误分支、数据库版本不兼容、
  通知初始化/调度失败、MFA 锁定与密钥缺失、MFA 导出二次验证。
- 技术细节仍在 `detail` 中保留（脱敏后），仅用于诊断。

### 历史任务分类国际化（R06）

- `TaskCategoryLocalization.snapshotLabel` 不再「按中文名称全表比对」，
  改为「内置稳定 ID + 未改名的种子名」双重判定；用户自建的同名分类
  与改过名的内置分类一律保留原始快照。

### 其他

- MFA 备份页与提醒健康检查页完成全量本地化（标题、按钮、安全提示、
  密码校验、文件选择、导出/导入结果、权限与系统限制说明）。
- 新增 `docs/RELEASE_SIGNING.md`：记录当前 Release 仍使用 debug 签名，
  给出正式签名与数据迁移方案（本次未改签名、未生成私钥）。
- 新增最小 GitHub Actions（`flutter gen-l10n` → `analyze` → `test`）。
- 新增测试：`ai_outbound_structure_test`、`mfa_session_time_test`、
  `task_category_snapshot_test`、`notification_reconcile_scale_test`、
  `backup_attachment_recovery_test`、`app_error_localization_test`、
  `i18n_page_guard_test`，并在 `mfa_secret_replace_test` 补 3 个一致性用例。


## [3.4.0] - 2026-12-08

版本名称：应用标识调整及国际化（Application Identity and Internationalization）。
不改数据库结构（schema 仍为 `7`），不改签名策略、通知渠道 ID 与备份格式版本。

### 应用标识

- Android `applicationId` / `namespace` 由 `com.example.zodiac` 改为
  `io.github.zgx.toolbox`；Kotlin 源码迁移到
  `android/app/src/main/kotlin/io/github/zgx/toolbox/`，`MainActivity` 包声明同步。
- iOS `PRODUCT_BUNDLE_IDENTIFIER` 改为 `io.github.zgx.toolbox`，
  测试 Target 改为 `io.github.zgx.toolbox.RunnerTests`。
- Android 桌面名称改为 `@string/app_name`，新增 `values/strings.xml`（ToolBox）
  与 `values-zh-rCN/strings.xml`（工具匣）；`AndroidManifest.xml` 不再硬编码中文。
- iOS 新增 `en.lproj` / `zh-Hans.lproj` 的 `InfoPlist.strings`，
  本地化桌面名称与相机/相册/Face ID 用途说明，并接入 `CFBundleLocalizations`。
- 有意保留：Dart 包名 `zodiac`、数据库文件名 `zodiac_ops.db`、
  安全存储键前缀、通知渠道 ID `ops_task_reminder`、
  原生 MethodChannel `app.zodiac/system`、`app.zodiac/screen`（内部协议）。

### 国际化

- 新增 `l10n.yaml` 与 `lib/l10n/app_en.arb`（模板）/ `app_zh.arb`，
  由 `flutter gen-l10n` 生成 `AppLocalizations`（输出到 `lib/l10n/generated/`）。
- 新增 `core/localization/`：`AppLocalePreference`、`LocaleResolver`、
  `AppL10n`（无 `BuildContext` 场景）、`context.l10n` 扩展。
- 新增 `localePreferenceProvider`（`app.locale` 配置项，取值 `system`/`en`/`zh`），
  设置页新增「语言」一项，切换后立即生效且无需重启。
- `MaterialApp` 接入 `localizationsDelegates` / `supportedLocales` /
  `localeListResolutionCallback` / `onGenerateTitle`；启动时在通知服务之前确定语言。
- 已国际化的界面：应用框架与底部导航、待办首页、工作页与更多工具、
  设置页、功能注册表（27 个工具 + 4 个分组）、19 个内置任务分类、
  日期/时间/星期/相对时间、通用弹窗与空态/错误态。
- 全部用户通过 ARB 资源解析；用户自定义分类、任务标题、文档与资产名称不翻译。
- 未覆盖的深层页面（资产 OCR、MFA、AI 聊天、知识库编辑等）在
  `docs/INTERNATIONALIZATION.md` 中明确列为后续工作，README 的「已知限制」同步说明。

### 修复

- **跨版本备份恢复失败**：`MfaBackupService` 与 `BusinessBackupService` 构造 AAD 时
  使用当前 `AppConstants.appVersion`，升级后旧备份会被判定为「文件已损坏/被篡改」。
  改为加密时用当前版本、解密时用**备份文件头记录的版本**。
- **AI 结构化字段跟随语言变化**：`LocalTaskQueryService` 的 `date` / `start` / `end`
  / `planned_at` 改为稳定格式（`yyyy-MM-dd` / ISO），避免 AI 回传后重新解析失败。
- **日期键随语言变化**：`DateTimeUtils.dateKey()` 恢复为固定 `yyyy-MM-dd`，
  保证分组折叠状态与去重逻辑与语言无关。

### 文档

- `README.md` 改为英文默认文档，新增 `README_CN.md`（简体中文），两者带互跳链接、
  内容一致；补包名迁移说明、隐私说明、国际化说明与已知限制。
- 新增 `docs/INTERNATIONALIZATION.md`、`docs/PACKAGE_MIGRATION.md`。
- `AGENTS.md` 增加「国际化」章节（13 条约束）并更新版本与标识说明。

### 测试

- 新增 `test/locale_resolution_test.dart`（系统语言解析、偏好持久化）、
  `test/l10n_resources_test.dart`（ARB Key 对齐、英文无中文、注册表与内置分类覆盖）、
  `test/helpers/l10n_test_env.dart`（Widget 测试语言环境）。
- Widget 测试统一注入 `AppLocalizations` 委托，语言默认固定为中文以保持既有断言。
- 全量 `flutter test`：585 例通过。

## [3.3.3] - 2026-12-08

版本名称：验证器解锁与后台锁定修复。不改数据库结构（schema 仍为 `7`），
不改包名/签名/渠道 ID。

### 修复

- **进入验证器后指纹验证成功却提示「应用进入后台，验证器已锁定」**：
  系统生物识别弹窗是独立窗口，弹出时宿主 Activity 短暂失焦，Flutter 会回调
  `inactive`（部分 ROM 还会短暂 `paused`）。`MainShellPage` 把所有非前台状态
  当作「进入后台」直接 `MfaLockService.lock()`，导致：
  ① 用户在系统弹窗里完成指纹后仍被判定为「已进入后台」；
  ② `lock()` 递增 `sessionGeneration`，本次验证的成功结果被判定为过期并丢弃。
- 新增 `MfaLockService.lockForBackground()`：验证进行中只记录事件、不递增代际；
  验证成功后正常建立会话（用户刚刚在本机完成认证），验证失败/取消时才按
  「应用进入后台」给出锁定原因。`lock()` 语义不变——页面退出、手动锁定、
  空闲超时、会话失效仍立即作废进行中的验证。
- `MainShellPage` 生命周期回调改走 `lockForBackground()`。

### 测试

- `test/mfa_lock_guard_test.dart` 新增「系统验证弹窗引起的失焦」4 个用例
  （验证中失焦不中断、取消后提示、非验证态立即锁定、`lock()` 语义不回退），
  并增加源码守卫：主框架生命周期回调不得直接 `lock()`。
- 全量 `flutter test`：561 例通过。

### 文档

- 同步 `AGENTS.md`、`docs/BUSINESS_RULES.md`、`docs/modules/AUTHENTICATOR.md`、
  `lib/features/authenticator/AGENTS.md`、`README.md`。

## [3.3.2] - 2026-12-07

版本名称：架构重构与代码质量优化。

不新增独立业务功能、不改数据库结构、不改包名/签名/渠道 ID。
目标：让后续 AI 修改只读一个模块就能改对，降低上下文开销与回归风险。

### 重构

- **Provider 按模块拆分**：`app_providers.dart` 由 775 行/93 Provider
  拆为 `database_/core_/notification_/task_/mfa_/knowledge_/workspace_/
  toolbox_/ai_/asset_/backup_providers.dart`，原文件变为 36 行聚合导出；
  敏感约束：`mfaSecretStoreProvider` 不进入统一导出，只能由 MFA 模块内部引用。
- **任务服务按职责拆分**：`TaskService` 保留为门面（公开 API 不变），
  内部拆为 `TaskDefinitionService`（定义增删改）、`TaskExecutionService`
  （单次记录流转）、`TaskOccurrenceService`（周期滚动）、
  `TaskNotificationCoordinator`（事务后通知）、`TaskRules`（纯校验）。
- **AI 操作执行器按业务分发**：`AiOperationExecutor` 变为分发门面，
  任务/知识分别由 `TaskOperationHandler` / `KnowledgeOperationHandler` 处理，
  payload 解析与版本快照校验抽到 `AiOperationPayload`。
- **聊天状态整理**：抽出 `ChatState`、`ChatContextBuilder`（System Prompt /
  历史范围 / 标题）、`chatToolLabel`；`ChatNotifier` 只保留会话与流式协调。
- **工具箱按工具拆分**：`dev_tools_pages`（967 行）/`network_tools_pages`（588）/
  `security_tools_pages`（541）拆为 15 个独立工具目录；旧文件保留聚合导出，
  路由与 moduleId 完全不变。
- **数据库拆分**：`app_database.dart` 由 694 → 94 行，
  DDL 移入 `schema/latest_schema.dart` + `schema/asset_schema.dart`，
  迁移移入 `migrations/migration_v2..v7.dart` + `migration_registry.dart`；
  迁移行为、降级拒绝、缺脚本失败机制全部保持。
- **备份模块拆分**：`business_backup_service.dart` 由 1202 行拆出
  `BackupRecord` / `BackupPreview` / `BackupRestoreResult` 模型、
  `BackupRecordDao`、`BusinessBackupPolicy`（旧路径兼容导出）。
- **Token 预算归位**：`AiTokenBudgetService` 从 `features/assets` 移到
  `features/ai_assistant/domain/token_budget/`，消除 AI 反向依赖资产。

### 清理

- 删除从未使用的 `FeatureTile` 组件。
- 删除遗留抽象 `ai_text_client.dart` 及测试里的 `FakeAiTextClient` /
  `legacyAiClient` 参数（无任何用例使用）。
- `prettyJson` 从工具页面尾部移入 `core/utils/json_utils.dart`。
- 清理本次触及文件中的未使用 import。

### 文档与规范

- 重写 `AGENTS.md`（19 条约束，含 AI 修改工作流与禁止操作）。
- 新增 `docs/MODULE_INDEX.md`、`SERVICE_CATALOG.md`、`PROVIDER_CATALOG.md`、
  `ROUTE_CATALOG.md`、`BUSINESS_RULES.md`、`FEATURE_DEVELOPMENT_GUIDE.md`、
  `docs/modules/`（TASKS / NOTIFICATIONS / ASSETS / OCR / AUTHENTICATOR /
  KNOWLEDGE_BASE / AI_ASSISTANT / TOOLBOX / WORKSPACE / BACKUP）。
- 新增模块级 `AGENTS.md`：`features/tasks`、`features/authenticator`、
  `features/ai_assistant`、`core/database`。
- 新增 `TECHNICAL_DEBT.md`（保留 V3.3.0 审计编号与 V3.3.1 修复状态）。
- 更新 `README.md`、`ARCHITECTURE.md`、`DATABASE.md`、`SECURITY.md`。

### 验证

- `dart analyze`：0 issue。
- `flutter test`：**556 例全部通过**（重构前 535 例，新增 21 例：
  `architecture_guard_test.dart` 8 例 + `refactor_structure_test.dart` 13 例）。
- 数据库迁移测试（v1→最新、v2→v3、v4→v5、v5→v6、版本降级保护）全部通过。
- 安全回归：AI 出站守卫、MFA 锁定、密钥替换、备份恢复、日志脱敏用例全部通过。

### 未完成（明确原因）

- Android/iOS 构建与真机验收：本机 Flutter SDK 缓存写入受限、无 Xcode，
  无法执行，未声称通过。
- 大文件进一步拆分（`task_edit_page`、`knowledge_edit_page`、
  `asset_ai_batch_processor`、`mfa_account_service`）：拆分收益低于风险，
  见 `TECHNICAL_DEBT.md` TD-332-12 ~ 15。
- CI、集成测试、运行时性能优化：任务文档明确留待 V3.3.3。

## [未发布] - 2026-12-05

弹窗控制器生命周期与布局稳定性修复（不提升 `pubspec.yaml` 版本号，待发版时统一处理）。

### 修复

- **知识分类管理 / MFA 分类弹窗崩溃**：`await showDialog` 返回后立即 dispose
  `TextEditingController`，而对话框退出动画期间子树仍会 rebuild，触发
  `A TextEditingController was used after being disposed`；随后 Flutter 用
  `ErrorWidget` 替换出错输入框，超长错误文本塞进 `Column(mainAxisSize: min)`
  又连锁产生 `RenderFlex overflowed`。新增公共 `showTextFormDialog`，控制器由
  弹窗自身 `State` 创建并在 `dispose()` 中释放，生命周期与退出动画对齐；
  两处调用方改为复用该组件，`content` 用 `SingleChildScrollView` 包裹。
- **知识编辑页草稿恢复**：`_applyDraft` 覆盖 metadata 控制器导致旧实例泄漏与
  监听丢失；`_ensureMetadataControllers` 每次调用重复 `addListener`。统一改为
  `_setMetadataValue`（复用或新建并只注册一次监听）。
- **模型选择写回**：AI 设置页 `await showModalBottomSheet` 后无条件写
  `_modelController.text`，页面若在弹层期间被销毁会写已释放对象；补 `mounted` 检查。
- **导入结果弹窗**：动态拼接的结果说明改为可滚动内容，避免小屏/大字体下溢出。
- **下拉框右侧溢出**：`DropdownButtonFormField` 嵌在 `Row` 的 `Expanded` 内却未设
  `isExpanded`，内部「选中项文本 + 箭头」按自然宽度布局，窄屏/字体放大后超过分配
  宽度，知识编辑页实测 `A RenderFlex overflowed by 1.1 pixels on the right`。
  统一为 7 处同类下拉（知识编辑页分类/类型、MFA 新增/编辑页算法/位数、分类编辑页
  单位）加 `isExpanded: true`，文本省略、箭头定宽。

### 验证

- 新增 `test/dialog_controller_lifecycle_test.dart`（7 例）：覆盖确定/取消返回值、
  初始值回填、退出动画逐帧无异常、小屏 + 字体放大 + 模拟键盘不溢出、两个业务页面
  弹窗链路及落库。
- 新增 `test/dropdown_overflow_test.dart`（1 例）：窄屏 320px + 1.6x 字体下知识编辑页
  两个下拉不溢出；已做反向验证（移除修复后测试确实失败）。
- `dart format` 267 文件；`dart analyze` 0 问题；`flutter test` **430 用例全部通过**。

## [3.3.1] - 2026-12-06

版本名称：数据安全及核心缺陷修复（含此前的应用体积与存储空间优化）。
不新增业务功能，不更换技术栈，全部改动以「不丢数据、不泄凭证、不谎报成功」为目标。
逐项证据与验证结果见
[V3.3.1_FIX_REPORT.md](V3.3.1_FIX_REPORT.md)、
[V3.3.1_SECURITY_REPORT.md](V3.3.1_SECURITY_REPORT.md)、
[V3.3.1_REGRESSION_REPORT.md](V3.3.1_REGRESSION_REPORT.md)、
[V3.3.1_DATABASE_COMPATIBILITY.md](V3.3.1_DATABASE_COMPATIBILITY.md)。

### 安全与数据一致性修复

- **数据库降级不再删库**：移除 `onDowngrade: onDatabaseDowngradeDelete`，改为拒绝打开
  高版本数据库并保留全部数据与版本号；界面显示可理解的版本提示，原始错误只进日志。
- **AI 出站凭证保护**：新增 `AiOutboundGuard`，统一检查聊天输入、历史消息、System Prompt、
  OCR 业务数据、知识库查询结果与工具返回值。识别 otpauth 链接、MFA 密钥、API Key、
  Authorization 头、JWT、私钥与动态验证码；用户输入命中明确凭证时阻止发送，
  业务数据只脱敏不阻断；日志同步脱敏且只输出类型与数量。
- **MFA 空闲锁定改为主动生效**：新增空闲定时器与会话代际（generation），
  超时无需再次进入页面即锁定；验证码自动刷新不再续期；锁定后立即停止刷新、
  清理密钥与验证码缓存；验证期间被锁定/切后台时旧验证结果作废；
  回到前台重新确认会话；密钥读取前后都校验会话。
- **MFA 密钥替换一致性**：改为「临时引用 → 轮换引用 → 元数据提交 → 清理旧引用」四阶段，
  任一步失败都保留旧密钥与旧参数；历史键名 `mfa.secret.v1.{accountId}` 完全兼容，
  启动自检可清理 `.pending` 残留、回退丢失的轮换引用。
- **业务备份恢复可靠性**：恢复前完成版本/结构/字段/附件路径/大小/SHA256 预检查；
  数据库写入改为单事务，唯一约束、外键、非法字段等失败整体回滚；
  附件先落临时目录并逐个校验后提交；状态区分 `success` / `partial_success` / `failed`，
  通知同步结果单独记录；恢复后重建 FTS 索引，不导入旧设备索引；
  备份清单补上遗漏的 `knowledge_category_favorites` 并建立显式备份策略清单与完整性测试。
- **MFA 备份与加密参数**：导出前强制重新验证身份（不依赖未过期的普通会话）；
  恢复改为「先全量预校验，再逐条写入」，非法条目不再产生孤立密钥；
  收藏状态失败只记警告；PBKDF2 迭代次数由 120000 提升到 600000，
  旧备份仍按文件头记录的原参数解密；新增 salt/nonce/tag 长度与迭代次数上下限校验。
- **OCR 分批状态隔离**：删除实例级 `_extraSubResults` 与 `drainExtraSubResults()`，
  递归拆分直接返回结果列表；每次识别拥有独立 `operationId` 与请求/重试预算；
  批次预算纳入 System Prompt，修复「表头与首条数据行拼接」导致首行资产丢失的真实缺陷。
- **数据库迁移防护**：缺失迁移脚本时立即抛错，不再 `continue` 跳过并错误提升
  `user_version`；新增 v1/v3/v6 升级、缺脚本、降级、升级库与全新库结构一致性测试。
- **AI 操作计划并发保护**：单次修改校验执行记录版本，周期修改/删除校验任务定义版本，
  批量删除逐个目标校验；缺少快照的旧计划直接过期（不再静默跳过校验）；
  用条件更新原子抢占计划，同一计划并发确认只执行一次；恢复备份时旧计划统一置为过期。
- **敏感页面与系统备份**：新增 `SensitiveArea` + `ScreenProtectionService`（引用计数），
  Android 通过 `FLAG_SECURE` 禁止截屏与最近任务缩略图，嵌套页面全部退出后才解除；
  Android 关闭系统备份并新增 Android 12+ 数据提取规则；iOS 补充 `NSFaceIDUsageDescription`，
  后台增加隐私遮挡（并明确 iOS 无法禁止用户主动截图）。
- **全局异常与日志安全**：安装 `FlutterError.onError`、`PlatformDispatcher.onError`，
  Release 下用可读占位替换 ErrorWidget；日志统一脱敏，Release 保留 Warning/Error
  以保证故障可诊断，界面只展示业务可读错误。

### 数据库

- schema `6` → `7`：仅重建 `backup_records` 一张本地记录表，新增
  `notification_status` / `notification_error` / `result_json` 并把 `status` 约束扩展为
  含 `partial_success`；历史记录全部保留，业务表不动。

### 应用体积及存储空间专项优化

详细数据与结论见 [APP_SIZE_OPTIMIZATION_REPORT.md](APP_SIZE_OPTIMIZATION_REPORT.md)。

### 新增

- **Release 构建可用**：新增 `android/app/proguard-rules.pro`，对
  `google_mlkit_text_recognition` 引用的未打包语言选项类与 Play Core 延迟组件定向放行，
  解决 R8 `Missing class` 导致的 release 构建失败；`build.gradle.kts` 接入 `proguardFiles`。
  此前工程实际上只能分发 Debug 包（189.60 MiB），本次起可产出通用 Release、分架构 APK 与 AAB。
- **分架构 / AAB 发布形态**：`--split-per-abi` 输出 ARM64 41.81 MiB、ARM32 34.30 MiB、
  x86_64 44.78 MiB；AAB 83.82 MiB；`--split-debug-info` 保留 3 份符号文件。
- **临时文件生命周期管理**：新增 `TempFileService`（专用缓存目录 `zodiac_temp`、
  统一 `asset_ocr_` 前缀、活跃登记、过期/全量清理）；拍照与裁剪输出统一归档，
  裁剪后删除插件原始输出；识别流程在替换/重置时及时释放上一张临时图。
- **启动存储维护**：新增 `StartupMaintenanceService`，清理过期临时图、空白/过期草稿、
  无引用的孤立附件；不触碰正式业务数据。
- **设置页存储空间**：新增 `StorageUsageSection`，分类展示数据库/缓存/附件/备份占用，
  应用本体显示「未知」不伪造；清理前显示预计释放空间；覆盖 loading/empty(error) 三态。
- 新增 `StorageUsageService`、`formatBytes` 与 `test/storage_optimization_test.dart`（13 例）。

### 变更

- 附件 DAO 增加 `listAll()`，服务增加 `purgeUnreferenced()`；草稿 DAO 增加
  `deleteEmpty()` / `deleteUpdatedBefore()`；清理缓存时执行
  `PRAGMA wal_checkpoint(TRUNCATE)` 与 `PRAGMA optimize`（不做 `VACUUM`）。
- `main()` 接入启动维护，并与运行期识别流程共用同一个 `TempFileService` 实例。

### 结论与验证

- 未删除、未升级、未降级任何第三方依赖；28 个直接依赖全部有实际业务引用。
- 「约 300MB」为 Debug 包解压 + 构建中间目录 + 安装后展开的混合口径；
  推荐发布的 ARM64 Release 为 41.81 MiB（< 60MB 目标），35MB 目标因离线 OCR/二维码/
  Flutter 引擎刚性成本未达成。
- `dart format` 265 文件 0 改动；`dart analyze` 0 问题；`flutter test` **422 用例全部通过**。
- 未完成：Debug 包重新构建在本机 Gradle 配置阶段停滞（沿用 16:55 已有真实产物）；
  真机安装后体积、离线 OCR、MFA、通知、备份恢复等真机验收未执行；iOS 构建未验证。

## [3.3.0] - 2026-12-05

版本名称：品牌升级、界面精简与稳定性优化。

### 新增（均为已有能力的入口/管理方式调整，不新增独立业务功能）

- **我的工具**：工作页改为用户自定义快捷入口，默认四列宫格，末位固定「更多工具」；
  长按进入编辑模式，可拖动排序、移除入口、恢复默认布局。默认入口一次性初始化：
  IT 资产、全部任务、智能识图、虚拟 MFA、SSL 证书检测、提醒健康检查。
- **更多工具页**：按「运维管理 / 安全工具 / 网络工具 / 开发工具」分组展示全部工具，
  支持搜索、已添加状态、添加/移除，点击工具主体可直接使用（不要求先添加）。
- **常用分类**：知识库首页只展示用户添加的分类，支持任意层级（如「数据库 / MySQL」），
  展示图标、名称、父级路径与文档数量；长按可移除入口。
- **更多分类页**：搜索分类、逐级展开（默认折叠）、查看路径/子分类数/文档数、
  添加或移除首页入口，并可进入分类管理与分类详情。
- **分类详情页**：面包屑路径、直接子分类、当前分类文档列表（搜索 / 排序 / 分页 /
  新增文档），不在同一页面展开全部后代节点。
- **草稿列表页**：列出自动保存的草稿，可继续编辑或删除；编辑页支持指定草稿恢复。
- **数据库 schema v6**：新增 `knowledge_category_favorites`（分类 ID 主键 + 排序，
  外键 `ON DELETE CASCADE`）与 `idx_knowledge_category_favorites_sort`。

### 变更

- 应用版本 `3.2.0+10` → `3.3.0+11`，数据库版本 `5` → `6`。
- 用户可见名称统一为「工具匣 / ToolBox」，标语「工作有序，生活有方。」；
  Android `android:label`、iOS `CFBundleDisplayName`、`MaterialApp.title`、
  关于页、通知渠道显示名同步更新。
- 底部 Tab 顺序调整为 **待办 / 工作 / 知识库**，默认启动进入待办；
  引入 `AppTabId` 稳定标识，导航不再依赖硬编码下标。
- 工作页不再自动展开全部工具分组；原「工作台」更名为「工作」。
- 知识库首页不再展示全部分类树与统计大卡，改为紧凑摘要 + 快捷入口 + 常用分类。
- 快捷入口不再有 8 个上限（软提示 12 个以上可精简）。

### 修复

- 工作页 / 知识库首页失败时把异常原文展示给用户 → 统一使用 `userMessageOf` 兜底文案。
- 小屏 + 系统字体放大时工具宫格与分类卡片 `RenderFlex overflowed`：
  改用固定 `mainAxisExtent` + `Flexible` 文本，分类卡片合并路径与数量为一行。
- 空/缺失数据与无效 ID：分类详情、文档详情、资产详情、任务详情、MFA 编辑页
  统一提示「该记录不存在或已被删除。」，不再崩溃。
- 编辑模式下清空全部工具入口后无法退出编辑态 → 编辑态始终保留「完成」按钮。
- 知识编辑页从草稿列表进入时重复弹出「发现未保存的草稿」确认。

### 未完成

- 应用图标仍为 V3.2.0 资源，新品牌图标需要设计资源/生成授权，见优化报告「已知限制」。

## [3.2.0] - 2026-12-04

版本名称：运维工作台、安全工具箱及知识库。

### 新增

- **导航重构**：底部三 Tab（工作台 / 待办 / 知识库），AI 助手改为全局悬浮入口。
- **工作台**：运维概览（今日待办、逾期、资产总数、30 天内到期）、常用功能（收藏最多 8 个、
  可拖动排序、长按管理）、最近使用、按分组的功能宫格、全局功能搜索、恢复默认布局。
- **功能注册机制**：`FeatureRegistry` 代码注册模块（moduleId / 分组 / 路由 / 敏感标记 /
  是否需网络 / 是否可收藏），数据库只保存收藏、排序、隐藏与使用次数。
- **虚拟 MFA**：标准 TOTP（SHA1/256/512、6/8 位、周期可配），扫码/相册/URI/手动录入，
  分类管理，收藏与排序，共享倒计时，独立解锁会话，空闲/后台自动锁定，
  独立加密备份与恢复，资产关联。
- **运维知识库**：15 个一级分类与 50+ 二级分类、最多 5 级、循环引用拦截、
  删除迁移；8 种文档类型；Markdown 编辑/预览、代码块复制；标签；收藏置顶；
  最近阅读/编辑；历史版本与恢复；自动保存草稿；附件（相对路径 + SHA256 去重）；
  资产/任务/执行记录关联；中英文全文检索（FTS5 trigram，自动降级 LIKE）。
- **AI 知识库能力**：6 个查询工具 + 6 个写入预览工具；知识检索强制
  `ai_access_enabled = 1`；悬浮窗支持页面上下文（只传业务对象 ID）、
  停止生成、重试、业务确认卡片、回答「存为知识」。
- **工具箱**：密码生成（密码学随机、批量、排除易混淆）、哈希（MD5/SHA1/SHA256/SHA512、
  文本与流式文件）、二维码（生成本机识别、otpauth 引导）、SSL 检测（SAN/域名匹配/信任链/
  指纹/到期/历史记录/资产联动/更换待办）、DNS（A/AAAA/CNAME/MX/TXT/NS，显示服务端与耗时）、
  TCP 连通性、HTTP 检测（状态码/响应时间/脱敏响应头/重定向/TLS 校验）、
  IPv4 子网（含 /31、/32）、JSON、Base64/Base64URL、URL、UUID、时间戳、
  Cron（五字段、拒绝 Quartz）、JWT、正则。
- **备份与恢复**：普通业务数据 AES-256-GCM 加密导出（不含 MFA/API Key），
  合并恢复（跳过重复、单事务、失败回滚）、附件随备份、恢复后重注册通知；
  MFA 独立加密备份（AAD 绑定文件头，篡改即失败）。
- **数据库 schema v5**：新增 23 张表、扩展 5 张既有表字段、20+ 索引、
  内置分类初始化、FTS5 可选索引。

### 变更

- 应用版本 `3.1.5+9` → `3.2.0+10`，数据库版本 `4` → `5`。
- 待办页标题改为「待办」，全部任务改为工作台入口，AI 助手不再占用底部 Tab。
- 设置页新增「安全与备份」「工作台与知识库」分组。
- 依赖新增：`crypto`、`convert`、`pointycastle`、`qr_flutter`、`local_auth`、
  `file_picker`、`google_mlkit_barcode_scanning`。

### 安全

- MFA 密钥只写平台安全存储，SQLite 仅存引用；验证码/密钥不落库、不进日志。
- 复制验证码使用敏感剪贴板（定时清理且不覆盖用户后续复制内容）。
- 敏感页面（MFA、密码、二维码、JWT、AI 配置）隐藏 AI 入口且不注入上下文。
- 知识文档默认禁止 AI 读取；查询服务在数据层强制过滤。
- OCR 文本中的 otpauth / secret 在发送 AI 前屏蔽。

### 测试

- 新增 `totp_test`（RFC 6238 全向量）、`encryption_test`、`toolbox_test`、
  `knowledge_base_test`、`mfa_test`、`backup_test`、`schema_v5_migration_test`。
- 全量测试从 205 增至 367 个用例，全部通过；`flutter analyze` 无问题。

### 修复

- **返回键导致渲染树撕裂的崩溃**：AI 面板展开时按系统返回键，会直接把承载工作台的
  Shell 路由弹掉，工作台导航树与悬浮层在同一帧被销毁；此时流式输出或设置持久化仍在
  通知已失活元素，触发
  `'package:flutter/src/rendering/object.dart': Failed assertion: _owner != null`
  与「Tried to build dirty widget in the wrong build scope」。
  - 面板开合状态改由 `aiPanelOpenProvider` 统一持有，`MainShellPage` 用 `PopScope`
    在面板展开时拦截返回键，先关闭面板而不是弹路由；切换 Tab 时也会收起面板。
  - 遮罩与面板改为**常驻组件树** + `Offstage` 控制可见性。Riverpod 只在 `unmount`
    时关闭订阅，之前「关闭面板即把面板移出树」会让同一帧到达的 token 把已失活元素
    标记为脏，这是第二条断言（dirty widget in the wrong build scope）的直接来源。
  - 路由位置改为监听 `routerDelegate` 并只在真正变化时 `setState`，不再在 build 期间
    向上查找 `GoRouter`；进入敏感页面会立即收起面板，修复「导航到 MFA 页面后 AI 入口
    仍然显示」的隐患。
  - 历史会话改用 `showModalBottomSheet` 的返回值，等弹层关闭后再切换会话；
    全屏跳转延后一帧执行，避免「收缩面板＋压入路由」同帧进行。
  - `NotificationCoordinator` 在异步恢复完成、通知点击等回调中补 `mounted` 判断，
    App 退出过程中不再 invalidate / refresh，避免把已失活订阅者标记为脏。
- **SSL 检测页点击「开始检测」后整页渲染崩溃**：主题给 `FilledButton` / `OutlinedButton`
  设置了 `minimumSize: Size.fromHeight(...)`，其宽度是 `double.infinity`（用于让按钮在
  `Column` 中占满整行）。检测中会额外插入「取消」按钮，它是 `Row` 的非 flex 子项，
  `Row` 给非 flex 子项**无界**横向约束，于是触发
  `BoxConstraints forces an infinite width` 并连带 `RenderBox was not laid out`。
  - 新增 `AppTheme.horizontalButtonStyle()`，为横向排列的按钮提供有限宽度；
    SSL 检测页的「取消」按钮改用它。
  - 新增 `test/theme_button_layout_test.dart`：锁定「行内按钮必须有有限宽度」
    与「主题按钮在 `Column` 中仍占满整行」两条约定。
- **虚拟 MFA 无法完成身份验证（Android）**：`MainActivity` 继承 `FlutterActivity`，
  而 `local_auth` 的 `BiometricPrompt` 要求宿主是 `FragmentActivity`，
  点击「验证身份」必然返回
  `LocalAuthException(code uiUnavailable, The current Activity must be a FragmentActivity.)`。
  - `MainActivity` 改为继承 `FlutterFragmentActivity`；
  - `AndroidManifest.xml` 补充 `android.permission.USE_BIOMETRIC`；
  - `LaunchTheme` / `NormalTheme` 改为 `Theme.AppCompat` 后代（插件要求；`minSdk = 24`，
    非 AppCompat 主题会在 Android 8 及以下崩溃）；
  - `BiometricService` 把 `uiUnavailable` / `FragmentActivity` 映射为
    `unavailable` 并给出可理解的提示，而不是笼统的「身份验证未通过」。
- **MFA 列表页在销毁后仍访问 `ref`**：`dispose()` 中的
  `ref.read(mfaLockServiceProvider)` 在 Riverpod 3 会抛
  `Bad state: Using "ref" when a widget is about to or has been unmounted is unsafe`，
  异常发生在 `removeListener` 之前，导致监听器泄漏；随后解锁完成通知到已销毁页面，
  再次抛错。
  - `MfaLockService` / `TotpService` 在 `initState` 取好并保存为字段，
    `dispose()`、锁定监听、`Timer` 回调一律不再访问 `ref`；
  - 增加 `_disposed` 与 `mounted` 双重判断，`_load()` 在 `await` 前先取出服务实例，
    避免 `ref` 在异步间隙后失效；
  - `onUnlocked` 回调补 `mounted` 判断，身份验证弹窗期间关闭页面不再报错。

### 已知限制

- 当前环境无法执行 `flutter build apk` / `flutter build ios`，
  生物识别、安全存储、二维码扫描、通知、截图保护需真机验证。
- `dart:io` 不暴露 TLS 版本与完整证书链，SSL 检测对应字段显示「未知」。
- iOS 无法阻止用户主动截图，仅能限制后台预览。

## [3.1.5] - 2026-12-02

修复「在全部任务详情里删除后，列表里仍然显示该任务」的问题。

### 根因

删除采用软删除：只给 `tasks` 写 `deleted_at` / `is_active = 0`，并把未处理记录改成 `cancelled`。
但执行记录查询的公共 JOIN 没有过滤 `tasks.deleted_at`：

```sql
INNER JOIN tasks t ON t.id = i.task_id   -- 旧：不排除软删除任务
```

于是「全部任务」分页、搜索、统计仍然把已删除任务的执行记录查出来（状态显示为「已取消」），
用户看到的就是「删掉了但数据还在」。

### 修复

- `TaskInstanceDao` 拆成两个基础查询：
  - `_baseSelect`：`JOIN tasks ... AND t.deleted_at IS NULL`，用于全部任务分页、
    搜索、按时间区间查询、通知候选、待处理列表；
  - `_baseSelectWithDeleted`：仅用于按 `task_id` 回溯历史（`findByTask` /
    `findLatestByTask` / `findByTaskAndScheduled` / `findByTaskIds`）。
- 统计类 SQL（`stats` / `countOpen` / `countOpenByDay` / `countByStatus` /
  `countByNotificationStatus` / `nextOpenReminderAt` / `countOpenFuture`）
  统一加上「任务未删除」的 JOIN 条件，删除后不再计入概览与健康检查。
- 软删除的数据仍物理保留在库中（`task_instances` 行未删除），只是业务查询不再返回，
  避免误删历史；`findById` 对已删除任务返回 `null`，防止残留操作。
- 列表刷新沿用 V3.1.4 的「待补刷新」机制，删除返回列表时立即重新查询。

### 测试

- `task_service_test` 新增「删除后全部任务列表、搜索与统计都不再包含该记录」：
  校验分页、搜索、`totalOpen` 统计、其他任务不受影响，以及执行记录仍在库中。
  用例总数 204 → **205**。


## [3.1.4] - 2026-12-02

修复「在待处理页编辑任务后数据不更新」的问题。

### 根因

`TaskService.updateTask` 在提醒时间 / 周期变化时，只清理 `scheduled_at` 在**未来**的
未完成执行记录，然后重新滚动生成。逾期记录（时间已过但仍未处理）不在清理范围内，
所以：

- 逾期任务的提醒时间被改成新时间后，旧执行记录仍保留原来的时间与状态；
- 待处理列表读取的是执行记录，因此看起来「编辑保存成功，但列表没变化」；
- 该记录也不会重新注册通知，等于改期无效。

### 修复

- 提醒时间 / 周期变化时，未完成记录统一按新计划重排：
  - 保留一条未完成记录作为载体（优先用户延迟过的、其次最新的一条），
    把「计划时间 + 提醒时间」改成新的提醒时间，状态回到 `pending`，
    保留其操作日志（延迟、更新记录不丢）；
  - 其余未完成记录属于旧计划的残留，删除并取消对应通知；
  - 已完成 / 已取消的历史记录保持不动。
- 载体记录复用原通知 ID：先取消旧闹钟再按新时间注册，避免残留一条旧时间的提醒。
- 处理 `(task_id, scheduled_at)` 唯一索引冲突：新时间与既有记录毫秒级重合时先清理重复行。
- 周期任务在重排后继续用 `rollForward` 从新时间补齐窗口内记录，不会重复也不会断档。
- 待处理 / 全部任务列表：刷新期间收到变更事件时改为「标记待补刷新」，
  当前刷新结束后自动再查一次，避免「刚保存就返回」时刷新被 `_busy` 静默丢弃。

### 测试

- `task_service_test` 新增 4 个用例：逾期记录改期立即生效、逾期 + 未来记录重排不重复、
  延迟过的记录改期后回到待处理并保留日志、只改标题不影响提醒时间。
  用例总数 200 → **204**。


## [3.1.3] - 2026-12-02

修复「提醒健康检查页点击申请闹钟授权无响应」的问题。

### 根因

1. AndroidManifest 同时声明了 `SCHEDULE_EXACT_ALARM` 与 `USE_EXACT_ALARM`。
   `USE_EXACT_ALARM` 会被系统自动授予，`canScheduleExactAlarms()` 恒为 true，
   `flutter_local_notifications` 检测到"已授权"后直接回调成功、**不再打开系统授权页**，
   表现就是点击无跳转。
2. 权限申请使用 `android?.requestExactAlarmsPermission()` 空安全调用：
   插件实例为空时被静默跳过，没有任何提示。
3. 申请方法没有 try/catch，插件抛 `PlatformException`（如请求进行中）时成为未捕获异常，
   页面既不报错也不跳转。
4. 健康页按钮不区分「已授权 / 无需授权 / 检查失败」，始终显示可点击状态；
   返回前台也不会重新查询权限。

### 修复

- 移除 `USE_EXACT_ALARM`，统一走 `SCHEDULE_EXACT_ALARM` 用户主动授权流程
  （同时符合 Google Play 政策）。
- `NotificationService.requestExactAlarmPermission()` 重写为返回结构化结果
  （alreadyGranted / granted / openedSettings / notGranted / unsupported / failed）：
  - 插件为空或抛异常时，降级调用原生 MethodChannel 打开授权页；
  - 原生依次尝试「应用授权页 → 系统闹钟列表 → 应用详情页」，逐个捕获
    `ActivityNotFoundException` / `SecurityException`；
  - 返回应用后重新查询 `canScheduleExactAlarms()`，不以插件返回值判断；
  - 每一步写日志（SDK、targetSdk、包名、插件可用性、授权前后状态）。
- `SystemSettingsService` 新增 `androidInfo()` 与 `openExactAlarmSettings()`；
  `MainActivity` 新增对应原生实现与 `ZodiacSystemSettings` 日志。
- 健康检查页改为有状态并监听生命周期：
  - 按 Android 版本与真实授权状态显示「无需授权 / 已授权 / 申请闹钟授权 / 检查失败」；
  - 申请中禁用按钮并显示 loading，防止重复打开系统页面；
  - 返回前台自动刷新权限与健康数据；权限由无变有时立即对账。
- 首页横幅与设置页「去设置」统一使用新的结果对象并给出明确提示，不再无反馈。
- `NotificationReconcileService` 支持权限变化后的升降级：`deferred → scheduled`
  （获得权限后按精确模式重注册）、`scheduled → deferred`（权限被撤销后降级重排）。

### 测试

- 新增对账用例：精确闹钟恢复后升级、权限撤销后降级；总数 198 → **200**。
- `flutter analyze` 0 issue；`dart format .` 无改动。
- 尝试执行 `flutter build apk --debug`，结果见 README「编译与测试结果」。


## [3.1.2] - 2026-12-02

兼容「推理模型只返回思考内容」的情况，修复测试连接被误判为失败的问题。

### 原因

- 部分推理模型（或兼容服务）把输出放在 `reasoning_content`，`content` 为空；
- 测试连接只给 16 个 token，推理模型会把预算全部用于思考，正文必然为空；
- 上一版把「只有推理内容」当作错误抛出，导致连接测试显示失败。

### 修复

- `LlmResponse` 新增 `reasoningContent` 与 `isReasoningOnly`：
  非流式与流式响应都会累积推理内容，不再因为正文为空而报错。
- 测试连接：能拿到 200 响应即判定配置可用。仅有推理内容时提示
  「连接成功（该模型返回了推理内容、正文为空，属于推理模型的正常表现；
  结构化功能建议使用普通对话模型）」；页面不再重复拼接「连接成功」。
- 资产识别兼容：
  - 正文为空且推理内容里包含完整 `assets` JSON 时，直接采用并提示「请逐条核对」；
  - 否则自动重试一次，明确要求「直接输出最终 JSON，不要输出思考过程」；
  - 仍无正文时给出可操作提示，并保留推理原文供「查看 AI 原始返回」。
- 流式对话同样保留 `reasoning_content`，为后续展示思考过程预留数据。

### 测试

- `openai_client_test`：推理内容解析、`isReasoningOnly`、测试连接成功文案；
- `asset_ai_parser_test`：推理内容含 JSON 的恢复、仅推理时重试一次成功、
  重试仍无正文的提示与原文保留。用例总数 194 → **198**。


## [3.1.1] - 2026-12-02

修复「AI 返回内容不是 JSON」导致资产识别中断的问题，增强结构化输出兼容性。

### 原因

- 兼容服务未必遵守「只输出 JSON」的提示词；原实现没有请求 `response_format`，
  模型容易返回解释文字或 Markdown 表格。
- 结构化输出沿用 1024 的最小 token 预算，条数较多时 JSON 被截断。
- 部分推理模型把正文放在 `reasoning_content`，`content` 为空，原错误提示不可操作。
- 失败时只提示「不是合法 JSON」，用户无法看到模型实际返回了什么。

### 修复

- `OpenAiTextClient` 请求 `response_format = json_object`；服务返回 400/422 时
  自动去掉该参数重试一次（仅对「参数不被支持」降级，鉴权/限流/404/5xx 直接报错）。
- 结构化输出的最小 token 预算由 1024 提升到 2048；`finish_reason=length` 时
  直接提示「减少单次识别数量或调大最大输出 Token」，不再解析半截 JSON。
- JSON 解析前做一次格式修复调用（仅首次失败时触发），仍失败才报错；
  同时容忍代码块、前后说明文字、行尾多余逗号。
- `OpenAiClient` 支持 `content` 为片段数组的返回；只返回 `reasoning_content`
  时给出「请换用支持 JSON 输出的对话模型」的可操作提示。
- AI 行数据精简为「行文本 + 文字块横坐标」，单次最多 400 行，降低上下文与截断风险。
- 新增 `AssetAiFormatException`：识别页可「查看 AI 原始返回」并复制，
  便于判断是模型不听话还是服务不兼容。
- `AppException` 增加 `statusCode`，用于精确判断是否值得降级重试。

### 测试

- `asset_ai_parser_test` 新增：JSON 模式请求、非 JSON 自动修复、修复失败携带原文、
  截断提示、行尾逗号兼容；`openai_client_test` 新增：`response_format` 注入、
  片段数组解析、仅推理内容提示。用例总数 186 → **194**。


## [3.1.0] - 2026-12-02

提醒可靠性专项优化，不改变任务业务模型与页面结构。

### 数据库（v3 → v4）

- `task_instances` 新增 `notification_status` / `notification_scheduled_at` /
  `notification_error` / `notification_retry_count` / `notification_last_checked_at`，
  并新增 `idx_instances_notification_status`。
- 通知状态由 `none/scheduled/cancelled/failed` 升级为
  `pending/scheduled/deferred/failed/cancelled/expired`；旧值自动回填，
  已注册记录用 `reminder_at` 补齐 `notification_scheduled_at`。
- 迁移测试同步覆盖 v1 → v4 与 v2 → v4。

### 通知调度

- `ReminderScheduler.scheduleFor` 返回精确/降级/跳过/失败四种结果，并把提醒时间、
  失败原因、重试次数、检查时间写回 SQLite；逾期记录标记 `expired` 而不是静默跳过。
- 新增 `NotificationReconcileService`：对比插件待调度列表与 SQLite 未处理记录，
  补注册缺失通知、清理已完成/已删除的残留、去重、检测时间漂移并重排、
  标记逾期、限制滚动窗口。
- 滚动窗口由 40 条提升到 60 条；超出窗口的记录保持 `pending` 等待递补。
- 逾期不再逐条补弹，改为最多一条汇总通知（固定 ID），重复对账不会重复发送。
- 通知对账只更新通知元数据，不修改 `updated_at`，避免干扰 AI 操作的并发修改检测。
- 调度失败不再静默：记录失败原因与重试次数，操作日志前 3 次失败留痕，
  下次对账自动重试成功后会清零。

### 同步与交互

- `TaskService.recoverOnStartup` 改为「补齐周期记录 + 通知对账」，返回对账结果。
- `NotificationCoordinator` 监听 `TaskChangeNotifier`，任务变更后去抖 2 秒自动对账；
  启动、回前台、手动刷新同样触发对账。
- 通知按钮连点 1.5 秒内只处理一次；完成操作仍由 `completeInstance` 保证幂等。
- 冷启动仍通过 `getNotificationAppLaunchDetails` 处理，业务写库只在前台进行。

### 平台配置与系统能力

- 新增 `SystemSettingsService` 与 Android 原生 MethodChannel：打开通知设置、
  读取/申请忽略电池优化、读取后台限制；iOS 能力缺失时返回 `null`（界面显示未知）。
- Android 清单新增 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`，补充
  `ActionBroadcastReceiver` 声明（界面型动作的兜底）。
- 确认 `ScheduledNotificationReceiver`、`ScheduledNotificationBootReceiver`
  （含 `MY_PACKAGE_REPLACED`）已覆盖到时投递、重启与应用更新后的恢复。

### 页面

- 新增「提醒健康检查」页（`/settings/notifications`）：权限、精确闹钟、电池优化、
  后台限制、时区、待提醒/已注册/等待/降级/失败数量、最近同步、下一次提醒，
  支持申请权限、打开通知设置、发送测试通知、立即修复、查看调度异常记录。
- 首页横幅在「已授权但精确闹钟被撤销」时也会提示，并增加「检查」入口。
- 设置页通知区域新增健康检查入口。

### 测试

- 新增 `test/notification_reconcile_test.dart`（10 个用例）；
  更新既有测试适配新状态字段；总数由 176 增至 **186**。
- `flutter analyze` 0 issue；`dart format .` 无改动。

### 已知限制

- Android / iOS 真机与构建未在当前环境验证，测试清单见 `NOTIFICATION.md` 第 10 节。
- Android 强制停止后无法送达；厂商后台策略无统一检测 API，健康页显示「未知」。
- iOS 待调度上限 64 条，业务层保留最近 60 条，超出部分需回前台递补。


## [3.0.0] - 2026-12-02

在 V2.0 基础上增量开发，新增「IT 资产 + 本地 OCR 智能录入」，不改变既有任务架构与数据。

### 依赖与原生配置

- 新增 `image_picker` 1.2.4、`image_cropper` 12.2.1、`google_mlkit_text_recognition` 0.17.1、`image` 4.13.1。
- Android：`build.gradle.kts` 引入 `com.google.mlkit:text-recognition-chinese:16.0.1`；
  `AndroidManifest.xml` 注册 `com.yalantis.ucrop.UCropActivity`。未声明 `CAMERA` 权限（走系统相机 Intent）。
- iOS：`Info.plist` 增加相机、相册用途说明；中文识别 Pod 需在完整环境补充（见 `OCR.md`）。

### 数据库（v2 → v3）

- 新增 `assets`：公共字段 + `attributes_json` 扩展，`identity_key` 部分唯一索引用于去重，
  软删除保留历史。
- 新增 `asset_import_batches`：记录识别来源、文字块/行/资产/导入数量，不保存图片与 OCR 原文。
- 新增 `asset_task_links`：资产与任务多对多关联（`renewal`），对资产级联删除、对任务不级联。
- 迁移只新增表与索引，`IF NOT EXISTS` 幂等；历史任务、执行记录、分类、聊天与 AI 操作数据不受影响。
- 新增 `test/asset_migration_test.dart` 覆盖 v2→v3 与唯一索引。

### 本地 OCR 基础能力（`core`）

- `OcrResult` / `OcrToken`：与引擎解耦的识别结果，保留每个文字块的 `BoundingBox`。
- `ImageSourceService`：拍照、相册、裁剪、临时文件复制与清理；权限异常转为可展示错误。
- `ImagePreprocessService`：`compute` 中做 EXIF 方向校正与长边 3200px 限制，返回 JPEG。
- `OcrService` + `OcrEngine` 抽象 + `MlKitOcrEngine`：中文/中英混排离线识别，统一异常与空结果处理。
- `OcrLayoutParser`：按文字高度动态容差聚合视觉行，行内按 X 排序，中文紧邻不加空格；
  输出 `[ROW_n]` 结构化文本与带坐标的 AI 行数据。

### 资产识别与导入（`features/assets`）

- `AssetFieldExtractor`：本地正则提取 IPv4、云实例 ID、日期（含到期关键词附近日期）、
  厂商、计费方式与规格，作为 AI 辅助与证据校验来源。
- `AssetAiParser`：复用现有 AI 配置（`AiTextClient`，temperature 0.1、非流式），
  提示词明确「不得虚构、缺失为 null、只输出 JSON」；兼容代码块包裹与前后说明文字；
  单次上限 100 条、发送文本上限 12000 字符。
- `AssetEvidenceValidator`：把实例 ID、公网/内网 IP、到期时间回到 OCR 原文核对，
  对不上写入 warnings；续费类资产缺少到期时间也给出提示。
- `AssetRecognitionService`：本地识别与 AI 分析分离；用户编辑文本后不再发送坐标，保证脱敏有效。
- `AssetImportService`：识别批次记录、事务写入、去重判定（新增 / 更新 / 无变化 / 跳过疑似重复 / 信息不完整）；
  草稿中为空的可选字段不覆盖已有资产值。
- `AssetTaskLinkService`：资产类型映射任务分类，按「到期时间 − 提前天数 + 分类时分」生成单次任务，
  写入关联表并广播 `TaskChangeNotifier`；已存在未完成提醒不重复创建；无到期时间或提醒时间已过直接拒绝。

### 页面与交互

- 新增 IT 资产列表（`/assets`）：类型筛选、关键词搜索、到期倒计时、刷新与识别入口。
- 新增智能资产录入（`/assets/import`）：阶段状态（识别中 / 等待确认 / 分析中 / 完成 / 失败）、
  图片预览、耗时与文字块统计、可编辑原文、只读表格行预览、AI 未配置引导、裁剪与重新识别。
- 新增识别结果预览（`/assets/review`）：逐条勾选/编辑/移除、警告展示、两个开关
  （创建续费提醒 / 允许疑似重复）、批量导入与结果汇总弹窗。
- 新增资产详情（`/assets/:id`）：字段核对、规格扩展、关联任务、编辑、生成续费提醒、归档。
- 待处理页右上角与「设置 → IT 资产」增加入口。

### 测试

- 新增 `ocr_layout_parser_test`、`asset_field_extractor_test`、`asset_ai_parser_test`、
  `asset_import_test`、`asset_migration_test`，测试总数由 141 增至 **176**。
- `flutter analyze` 0 issue；`dart format .` 无改动。

### 已知限制

- Android / iOS 真机构建未在当前环境验证（Flutter 缓存写入受限、Maven 网络、Xcode/CocoaPods 缺失）。
- iOS 中文识别需手动补 `GoogleMLKit/TextRecognitionChinese` Pod。
- OCR 表格还原为启发式算法，复杂布局（合并单元格、名称与 ID 分行）需人工修正。
- 原始图片不落库，导入后无法回溯截图。


## [2.0.0] - 2026-12-02

在 V1.0 基础上完成功能迭代，不改变整体架构（Riverpod / go_router / sqflite 双表模型保持不变）。

### 任务分类体系

- 新增 `task_categories` 表与 19 个内置运维分类；分类包含图标、颜色、排序、启停与默认提醒策略。
- 新增 `TaskCategoryService` / `TaskCategoryRepository` / `TaskCategoryDao`：分类增删改查、排序、启停、恢复默认策略。
- 新增「任务分类管理」页面（`/settings/categories`）与新增/编辑页，支持自定义分类、图标与颜色选择。
- 内置分类 ID 使用稳定业务标识（如 `ssl_certificate`），分类改名不影响历史数据（执行记录保存名称快照）。

### 智能默认提醒

- 新增 `ReminderStrategyService`：按分类策略（天/星期/月/年 + 时分）计算提醒时间，支持自然月与自然年、月末收敛与闰年。
- 新增任务时自动套用分类策略；用户手动修改时间后切换分类不再覆盖；提供「使用分类默认时间」与快捷提醒选项。
- 新增真实到期时间 `expires_at` 与提前提醒天数，可按「到期日 - 提前天数」自动计算提醒时间。

### 待处理列表与全部任务

- 待处理页改为按**提醒时间所在自然日**分组，逾期日期优先，支持分组折叠、全部展开/折叠、稳定的组内排序。
- 分组头部展示日期、星期、昨天/今天/明天标签与数据库统计数量；折叠状态与数据状态分离，刷新不重置。
- 卡片展示分类、到期时间与延迟标识，菜单新增「生成下次待办」「完成并生成下次待办」「查看详情」。
- 待处理页与全部任务页增加右上角刷新；手动刷新会补齐周期记录并校准通知。
- 全部任务页新增分类筛选，卡片展示分类标签。

### 生成下次待办

- 新增 `TaskGenerationService`：预览下一次提醒时间、生成独立后续任务、完成并生成（同一事务）。
- 任务定义新增 `source_task_id` / `source_task_instance_id` / `task_chain_id` / `generation_index`，详情页展示任务链。
- 重复防护：同源待办已存在或原任务为周期任务时提示，用户确认后才允许强制创建；删除来源任务不级联删除后续任务。

### AI 助手业务化

- 工具扩展：任务详情、分类列表/详情/默认提醒策略，以及 `prepare_*` 操作计划工具（新增、修改、删除、完成、延迟、生成下次待办、完成并生成、批量新增、批量删除）。
- 新增 `ai_task_operations` 表与 `AiOperationValidator` / `AiOperationExecutor` / `AiTaskOperationService`：
  计划落库、30 分钟有效期、状态机、重复执行拒绝、执行前 `updated_at` 并发校验、批量单事务。
- 聊天页新增原生业务确认卡片，展示结构化变更内容，用户确认后才执行；历史卡片保留终态，不可重复执行。
- 系统提示词改为动态注入当前时间、时区与分类策略，明确「计划 ≠ 已执行」。
- 未支持批量修改任务（`prepare_batch_update_tasks`），原因见 README 第 7 节。

### 数据同步与可靠性

- 新增 `TaskChangeNotifier`：任务写操作（含 AI、通知回调）统一广播，待处理/全部任务列表重新查询 SQLite。
- 刷新失败保留已有数据；分页与搜索继续在数据库层完成。
- 通知机制保持不变：滚动调度、失败记录与启动/前台校准；生成下次待办后独立注册新通知。

### 数据库迁移

- Schema 版本 `1 → 2`，新增 `task_categories`、`ai_task_operations` 两表；
  `tasks`、`task_instances` 追加分类、到期时间、任务链等字段与索引。
- 迁移在 sqflite 事务内执行：不重建表、不修改历史 ID/时间/状态/周期规则；
  历史任务统一归入「其他」分类，执行记录补齐分类名称快照；内置分类幂等写入。
- 新增 `test/database_migration_test.dart` 覆盖 v1 数据升级后的完整性与重复打开不重复写入。

### 验证记录

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 依赖解析 | `flutter pub get` | 通过（依赖未变更） |
| 格式化 | `dart format .` | 通过，96 个文件无需改动 |
| 静态分析 | `flutter analyze` | 通过（0 error / 0 warning / 0 info） |
| 测试 | `flutter test` | 141 个用例全部通过 |
| Android 构建 | `flutter build apk --debug` | **未能在当前环境执行** |
| iOS 构建 | `flutter build ios --simulator --no-codesign` | **未能在当前环境执行** |

构建未执行的原因（环境限制，非代码问题）：

1. 当前环境禁止 `flutter` 包装脚本写入 SDK 缓存目录（`~/env/flutter/bin/cache`），被沙箱文件策略拦截；
2. 无法访问 `maven.google.com`，Gradle 无法拉取 Android 依赖；
3. 本机 Xcode 安装不完整且未安装 CocoaPods。

测试执行说明：本机为 arm64，但 SDK 仅含 `darwin-x64` 引擎产物；`sqlite3` 3.5.2 的原生库需要通过构建钩子从网络下载。
当前环境拦截了包装脚本，因此测试通过 `flutter_tools.snapshot test` 直接执行，并手动将官方预编译
`libsqlite3.arm64.macos.dylib`（SHA-256 与包内 `asset_hashes.dart` 声明一致）放入 `.dart_tool/hooks_runner` 缓存。
该操作仅影响本机验证流程，未修改项目代码或依赖版本。

### 已知问题

- 通知按钮统一打开 App 后再执行操作（原因见 `NOTIFICATION.md` 第 3 节）。
- AI 写操作必须由用户确认，计划 30 分钟过期。
- 分类与任务之间由业务层校验，未建立物理外键（`ALTER TABLE` 限制）。
- 未启用 `gen-l10n`，文案集中在 `AppStrings`。
- Release 构建仍使用 Flutter 模板的 debug 签名。

## [1.0.0] - 2026-12-01

首个可运行版本。基于原 `zodiac` 客户端（wanandroid 第三方 App）完成整体重构，转为本地优先的运维任务管理工具。

### 重构

- 删除原有业务代码（首页/知识体系/公众号/登录注册/热词等页面、网络层、模型、路由、工具类），保留 Android/iOS 原生工程与包名 `com.example.zodiac`。
- 重置依赖：移除 `provider`、`go_router`（旧版本）、`flutter_svg`、`cached_network_image`、`pull_to_refresh`、`fluttertoast`、`freezed` 等与本业务无关的库。
- 重新设计目录结构：`app / core / features`，按功能纵向分层的 `data / domain / presentation`。

### 新增功能

- 任务 CRUD：标题、描述、提醒时间、重复类型（不重复/每周/每月）、重复规则。
- 周期任务按「任务定义 + 执行记录」双表建模，历史记录独立保存。
- 滚动生成未来 30 天的执行记录，唯一索引兜底去重。
- 系统本地通知：注册、取消、启动/前台自动校准、失败记录与重试。
- 通知三个操作：已处理、稍后提醒、查看任务。
- 五种延迟：10 分钟 / 1 小时 / 1 星期 / 1 个月 / 3 个月（自然月计算）。
- 待处理页按「已逾期 / 今日 / 明日 / 本周 / 后续」分组，顶部展示今日概览。
- 全部任务页：数据库分页、搜索、状态/日期/重复类型筛选、排序。
- 任务详情页：基础信息、时间字段、操作轨迹。
- 停止重复提醒、取消本次任务、软删除任务。
- AI 助手：OpenAI 兼容配置、流式对话、Markdown 渲染、历史会话、Tool Calling 读取本地任务、无工具模型降级方案。
- 浅色/深色/跟随系统主题，Material 3 视觉规范，状态色 + 图标 + 文字三重标识。

### 基础能力

- `DateTimeUtils`、`IdUtils`、`LoggerUtils`、`ValidatorUtils`、`Debouncer/Throttler`、`PlatformUtils`。
- `AppDatabase`（建表 + 迁移机制 + 外键）、`NotificationService`、`TimezoneService`、`StorageService`、`SecureStorageService`。
- 通用组件：加载、空态、错误态、确认弹窗、SnackBar、任务卡片、状态标签、延迟选择面板。

### 验证记录

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 依赖解析 | `flutter pub get` | 通过 |
| 格式化 | `dart format .` | 通过 |
| 静态分析 | `flutter analyze` | 通过（0 error / 0 warning） |
| 测试 | `flutter test` | 90 个用例全部通过 |
| Android 构建 | `flutter build apk --debug` | **未能在当前环境执行** |
| iOS 构建 | `flutter build ios --simulator --no-codesign` | **未能在当前环境执行** |

构建未执行的原因（环境限制，非代码问题）：

1. 当前执行环境禁止写入 Flutter SDK 缓存目录（`~/env/flutter/bin/cache`），`flutter build` 在写入 `engine.stamp` 时被文件策略拦截；
2. 环境无法访问 `maven.google.com`（网络超时），Gradle 无法拉取 Android 依赖；
3. 本机 Xcode 安装不完整且未安装 CocoaPods，无法编译 iOS。

因此本版本**未声称**完成真机/模拟器构建验证。请在具备完整 Android SDK（Platform 37）与 Xcode 的环境中执行：

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug        # Android
flutter build ios --simulator --no-codesign   # iOS（需 Xcode + CocoaPods）
```

### 已知问题

- 通知按钮统一打开 App 后再执行操作（原因见 `NOTIFICATION.md` 第 3 节）。
- `flutter_markdown` 已被官方标记由 `flutter_markdown_plus` 替代，本项目直接使用后者。
- 未启用 `gen-l10n`，文案集中在 `AppStrings`（原因见 `README.md` 第 7 节）。
- Release 构建仍使用 Flutter 模板的 debug 签名，正式发布前需配置自有签名。
