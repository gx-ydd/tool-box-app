# 架构说明

## 1. 总体分层

```text
Presentation（Page / Widget / Provider）
        ↓
Domain（TaskService / TaskCategoryService / TaskGenerationService / ReminderScheduler / AI 编排 / 资产识别与导入）
        ↓
Data（Repository / DAO / Model）
        ↓
Core（Database / Notification / Storage / Utils / Widgets）
```

依赖方向单向向下：UI 不直接访问 SQLite，`core` 不依赖任何业务模块。

| 层 | 位置 | 职责 |
| --- | --- | --- |
| Presentation | `features/*/presentation` | 页面渲染、交互、状态订阅。`providers` 持有不可变状态对象 |
| Domain | `features/tasks/domain`、`features/ai_assistant/domain`、`features/assets/domain` | 业务规则：分类策略、周期计算、自然日分组、生成下次待办、通知调度、AI 工具与操作执行、资产识别与导入 |
| Data | `features/*/data` | 模型、SQL、仓储；只做数据存取与映射 |
| Core | `lib/core` | 数据库初始化、通知/时区/存储服务、工具函数、通用组件 |

## 2. 关键模块

### 2.1 任务数据模型

- `TaskDefinition`：任务定义（标题、描述、分类、到期时间、重复规则、首次提醒时间、时区、任务链、是否活跃）。
- `TaskInstance`：执行记录（计划时间 `scheduledAt`、当前提醒时间 `reminderAt`、状态、通知 ID、延迟次数、完成时间、标题/描述/分类名称快照）。
- `TaskActionLog`：操作日志（创建、修改、完成、延迟、取消、停止重复、删除、生成下次待办、通知失败）。
- `TaskCategory`：任务分类（图标、颜色、默认提醒策略、排序、启停）。

**为什么任务定义与执行记录分离**：周期任务需要保留每一次历史执行记录；拆分后修改任务只影响未来记录，历史快照不受影响。「生成下次待办」也复用这一设计：新任务有独立的定义、执行记录、通知与状态。

### 2.2 分类与提醒策略

```text
TaskCategoryService ── 分类 CRUD / 启停 / 排序 / 恢复默认策略
ReminderStrategyService ── 分类策略 → 具体提醒时间；到期时间 + 提前天数 → 提醒时间
```

- 内置分类由 `BuiltinCategories` 提供，`id` 为稳定业务标识（如 `ssl_certificate`），
  数据库初始化与 v2 迁移都使用 `INSERT OR IGNORE`，重复执行不会产生重复分类。
- 自然月/自然年计算统一走 `DateTimeUtils.addMonths` / `addYears`，正确处理月末与闰年。
- 分类默认提醒只是**录入建议**；真实到期时间独立保存在 `expires_at`。
- 分类改名不影响历史记录：执行记录保存 `category_name_snapshot`。

### 2.3 周期计算（`RecurrenceService`）

- 输入：上次计划时间（UTC）、重复类型、规则、任务时区。
- 输出：下一次计划时间（UTC）。
- 使用 `timezone` 包在任务时区内计算，避免设备换时区或夏令时导致时间漂移。
- 每月规则：日期不存在时收敛到当月最后一天；之后再按原始日期计算。
- `occurrencesInRange` 用于 AI 推算未来尚未生成记录的计划。

### 2.4 业务服务（`TaskService`）

`TaskService` 是任务业务**唯一门面**；V3.3.2 起内部按职责拆分为
`TaskDefinitionService`（定义增删改/停止重复）、`TaskExecutionService`
（单次记录完成/延迟/改期/取消）、`TaskOccurrenceService`（周期滚动）、
`TaskNotificationCoordinator`（事务后通知）、`TaskRules`（纯校验）。
公开方法与事务边界保持不变。

负责所有写操作，并保证：

- 「执行记录 + 操作日志」在同一事务内提交；
- 通知调度在事务之后执行，失败只记录状态，不阻断业务；
- 完成操作幂等；删除为软删除，历史记录保留；
- 分类变更时同步未完成记录的标题/描述/分类快照。

`rollForward` 负责向前滚动生成执行记录（30 天窗口、单次最多 8 条、
`task_id + scheduled_at` 唯一索引兜底去重）。

### 2.5 自然日分组（`TaskGroupingService`）

- 按 `reminderAt` 的本地自然日分组，逾期分组天然排在前面；
- 组内按提醒时间 → 创建时间 → ID 稳定排序；
- 分组数量来自数据库 `countOpenByDay()` 统计，不是当前已加载数量；
- 折叠状态保存在页面 State（`Map<String,bool>`），与数据状态分离，刷新不会重置；
- 页面用 `ListView.builder` 扁平化行数据，避免一次性构建全部卡片。

### 2.6 生成下次待办（`TaskGenerationService`）

- 两种模式：`generate(completeSource: false)` 与 `completeSource: true`；
- 完成 + 生成在同一 SQLite 事务中提交，通知调度在事务成功后执行；
- 新任务继承标题、描述、分类；重新生成 ID、提醒时间、通知 ID、状态；
- 不继承原任务完成时间、操作日志、延迟次数、到期时间与周期规则；
- 关联关系：`source_task_id` / `source_task_instance_id` / `task_chain_id` / `generation_index`；
- 重复防护：同源后续任务已存在或原任务为周期任务时抛出提示，用户明确确认后可强制创建。

### 2.7 全局任务变更同步（`TaskChangeNotifier`）

```text
TaskActionController / AiOperationExecutor / NotificationCoordinator
        ↓ notify(TaskChangeType)
TaskChangeNotifier（广播流）
        ↓
PendingTasksNotifier / AllTasksNotifier 重新查询 SQLite
```

- SQLite 是唯一事实来源，页面不维护独立数据副本；
- 通知回调、AI 操作、手动操作都走同一通知器；
- 后台 Isolate 的事件不依赖内存，App 恢复时由 `recoverOnStartup()` 检查并校准。

### 2.8 通知调度（`ReminderScheduler`）

- 只注册一次性通知，由业务层滚动维护，避免无限重复通知；
- 单次最多 40 条（iOS 上限 64，预留余量）；
- `syncAll`：取消残留通知、补注册遗漏、按时间优先注册最近记录；
- 失败写入 `notification_state = failed` 并记录日志，下次启动重试。

### 2.9 AI 助手

```text
ChatNotifier → AiChatEngine → OpenAiClient（SSE）
                    ↓
              AiToolRegistry ──查询──> LocalTaskQueryService → SQLite
                    └──prepare_*──> AiOperationValidator → AiTaskOperationService
                                                     ↓ 用户确认
                                            AiOperationExecutor → 业务服务 → SQLite
```

- `OpenAiClient`：端点归一化、流式解析、工具调用参数拼接、异常映射。
- `AiToolRegistry`：查询类工具 + `prepare_*` 计划类工具；工具失败返回 JSON 错误，保证对话可继续。
- `AiOperationValidator`：本地类型/业务校验，生成结构化计划（含分类策略、时间、变更前后对比）。
- `AiTaskOperationService`：计划落库、状态机（pending → executing → success/failed/cancelled/expired）、30 分钟有效期、重复执行拒绝。
- `AiOperationExecutor`：确认后执行，复用 `TaskService` / `TaskGenerationService`；执行前校验目标任务 `updated_at` 是否变化；批量操作单事务提交。
- `AiChatEngine`：最多 4 轮工具调用，模型不支持 tools 时降级为本地上下文注入。

### 2.10 资产识别与 OCR（V3）

```text
AssetScanPage（阶段状态机）
   ↓ AssetScanController
AssetRecognitionService
   ├── OcrService → MlKitOcrEngine（本地离线）
   ├── OcrLayoutParser（坐标还原表格行）
   └── AssetAiParser → AiTextClient → OpenAiClient（复用现有 AI 配置）
                                   ↓
                    AssetEvidenceValidator（原文核对）
   ↓
AssetReviewPage（人工确认/修正）
   ↓
AssetImportService → AssetRepository → assets / asset_import_batches
   ↓（可选）
AssetTaskLinkService → TaskService → 续费提醒任务 + asset_task_links
```

- **本地优先**：OCR 全程离线，原始图片不上传、不落库；只有用户点击「发送并分析」后，
  才把文字与行结构发给用户自己配置的 AI 服务。
- **分层边界**：`core` 只提供通用能力（图片、OCR、布局算法），
  资产相关的提示词、校验、去重与入库全部在 `features/assets/domain`，
  后续「拍照建任务」等场景可复用 `OcrService` + `OcrLayoutParser`。
- **不信任模型输出**：字段逐个回到 OCR 原文核对，对不上就标记待复核；
  单次上限 100 条、发送文本上限 12000 字符。
- **去重**：只用外部实例 ID 组成的 `identity_key` 自动合并；仅名称/IP 相同会提示重复。
- **任务联动**：按类型映射任务分类，按「真实到期时间 − 提前天数」生成单次任务；
  无到期时间不生成，已存在未完成提醒不重复创建。

详见 [OCR.md](OCR.md)。

## 3. 状态管理约定

- 统一使用 `Notifier` + 不可变状态类；可空字段使用 `T? Function()?` 形式以便显式清空。
- 异步加载完成后必须检查 `ref.mounted` 再写 `state`。
- 列表状态包含 `isLoading / isRefreshing / isLoadingMore / errorMessage / items / query / hasMore`。
- 刷新失败保留已有数据，只提示错误，不清空列表。
- 错误统一为 `AppException`，UI 只展示 `message`，`detail` 仅用于脱敏日志。

## 4. 路由

`go_router` + `StatefulShellRoute.indexedStack`：

- `/pending`、`/all`、`/assistant`：三个 Tab，各自保留导航栈与滚动位置。
- `/task/new`、`/task/:id`、`/task/:id/edit`、`/settings`、`/settings/ai`、
  `/settings/categories`、`/settings/categories/new`、`/settings/categories/:id`：
  挂在根导航器上，覆盖底部导航。
- `/assets`、`/assets/import`、`/assets/review`、`/assets/:id`：IT 资产列表、
  识别流程与详情，同样挂在根导航器上；`import` / `review` 声明在 `:id` 之前，
  避免被动态段吞掉。

## 5. 启动与生命周期

`main()` 顺序：日志 → 本地化 → 数据库 → 时区 → 配置存储 → 安全存储 → 通知服务 → `runApp`。

`NotificationCoordinator`（在 `MaterialApp.router` 的 builder 内）：

- 监听通知点击/按钮事件；
- 冷启动时消费 `getNotificationAppLaunchDetails` 的 payload；
- 回到前台时执行 `recoverOnStartup()`（补齐记录 + 校准通知）并广播任务变更。

## 6. 扩展指引

**新增一个页面**

1. 在 `features/<模块>/presentation/pages` 新建页面；
2. 在 `app/router/route_path.dart` 增加路径常量；
3. 在 `app/router/app_router.dart` 注册路由。

**新增一次数据库迁移**

1. `AppConstants.databaseVersion` +1；
2. 在 `AppDatabase._migrations` 中加入 `目标版本: 脚本`；
3. 更新 `DATABASE.md` 与迁移测试。

**新增一个 AI 工具**

1. 查询类：在 `LocalTaskQueryService` 增加方法；
2. 计划类：在 `AiOperationValidator` 增加计划构建，在 `AiOperationExecutor` 增加执行分支；
3. 在 `AiToolRegistry` 增加 schema 与 `execute` 分支；
4. 在 `ChatNotifier._toolLabel` 增加中文状态文案；
5. 在 `test/ai_assistant_test.dart` 覆盖参数解析、计划生成与执行。

---

## V3.2.0 新增模块

```text
lib/
├── app/
│   ├── shell/ai_floating_overlay.dart      # 全局 AI 悬浮入口 + 半屏面板
│   └── router/app_router.dart              # 三 Tab（V3.3.0：待办/工作/知识库）+ 全部页面路由
├── core/
│   ├── database/schema_v5.dart             # v5 DDL / 字段扩展 / 内置数据 / FTS5
│   ├── registry/                           # FeatureRegistry / FeatureDescriptor
│   ├── security/                           # 加密、剪贴板、生物识别、敏感数据守卫
│   └── services/app_settings_service.dart  # 新增配置项（工作台/知识库/MFA/网络/备份）
├── features/
│   ├── workspace/                          # 工作页：我的工具、更多工具、ToolPreferenceService
│   ├── authenticator/                      # MFA（TOTP、URI 解析、密钥存储、锁定、备份）
│   ├── knowledge_base/                     # 知识库（分类/文档/标签/版本/草稿/附件/检索）
│   ├── toolbox/                            # 安全/网络/开发工具（纯 Dart 域逻辑 + 页面）
│   ├── ssl_checker/                        # SSL 检测、DER 解析、检测记录与资产联动
│   └── backup/                             # 普通业务数据加密备份与合并恢复
```

分层约定：

- 页面只依赖 Provider，业务逻辑在 `domain/services`，数据访问在 `data/dao`；
- 纯算法（TOTP、Cron、子网、哈希、加密）不依赖 Flutter，可直接单元测试；
- 新增工具只需在 `FeatureRegistry` 声明，即可在「更多工具」出现并允许添加到工作页；
- MFA 密钥与 AI 隔离由服务层保证（`MfaSecretStore` 校验解锁会话；
  `SensitiveDataGuard` 控制入口与脱敏）。

---

## V3.3.0 结构调整

品牌升级为「工具匣」后，导航与首页结构做了收敛式调整，未改动既有分层：

```text
lib/app/router/
├── app_tab.dart          # Tab 稳定标识（tasks / workspace / knowledge）+ 默认启动页
├── route_path.dart       # 唯一路径来源；registered 列表用于校验注册表路由可达
└── app_router.dart       # branches 顺序按 AppTabId 声明生成

lib/features/workspace/
├── domain/workspace_shortcut_service.dart   # 我的工具：默认入口一次初始化 / 增删 / 排序
├── presentation/pages/workspace_page.dart   # 只渲染已添加工具（四列宫格 + 更多工具）
└── presentation/pages/more_tools_page.dart  # 全部工具：搜索 / 分组 / 添加移除 / 直接打开

lib/features/knowledge_base/
├── data/dao/knowledge_category_favorite_dao.dart      # 首页常用分类（schema v6）
├── domain/services/knowledge_shortcut_service.dart    # 默认常用分类 / 关联查询 / 增删排序
├── presentation/pages/knowledge_home_page.dart        # 快捷入口 + 常用分类 + 最近编辑 5 篇
├── presentation/pages/knowledge_categories_browse_page.dart  # 更多分类（默认折叠）
├── presentation/pages/knowledge_category_detail_page.dart    # 分类详情（直接子分类 + 文档）
└── presentation/pages/knowledge_drafts_page.dart      # 草稿列表（继续编辑 / 删除）
```

关键约定：

- **Tab 与页面映射单一来源**：`AppTabId` 的声明顺序即底部顺序，`AppRouter` 按
  `location` 生成分支，业务代码禁止写死 `goBranch(0/1/2)`。
- **入口可配置，功能不删减**：工作页与知识库首页只渲染用户添加的入口，
  但所有功能仍通过「更多工具」「更多分类」可达，路由与页面未删除。
- **快捷入口唯一事实来源**：工具入口只读 `tool_favorites`，分类入口只读
  `knowledge_category_favorites`；模块/分类的名称、图标、路由与文档数量实时关联，
  不复制到入口表，避免双写不一致。
- **默认入口一次性初始化**：`workspace.shortcuts_initialized` 与
  `knowledge.shortcuts_initialized` 在数据库写入成功后才置位；老用户已有配置直接继承，
  用户清空后不再重写。
- **首屏性能**：工作页只查询已添加工具；知识库首页固定 3 条 SQL（入口、分类、计数聚合），
  不递归加载全部层级，最近编辑数量受配置限制。

## V3.3.2 架构重构

本次不新增业务功能、不改数据库结构，只做「让下次修改更容易」的结构调整。

### Provider 分层

```text
lib/app/providers/
├── app_providers.dart          聚合导出（36 行，hide mfaSecretStoreProvider）
├── database_providers.dart     数据库实例 + 19 个 DAO
├── core_providers.dart         时区/存储/加密/文件/图片/OCR
├── notification_providers.dart 通知、调度、对账、权限状态
├── task_providers.dart         任务门面、分类、周期
├── mfa_providers.dart          MFA 密钥/锁定/账号/备份
├── knowledge_providers.dart    知识库文档/分类/搜索/附件
├── workspace_providers.dart    工作台入口
├── toolbox_providers.dart      工具箱与 SSL
├── ai_providers.dart           AI 客户端/工具/操作/上下文
├── asset_providers.dart        资产识别链路
└── backup_providers.dart       业务备份
```

依赖只能自下而上；反向 import 由评审与 `test/architecture_guard_test.dart` 把关。

### 数据库与备份拆分

```text
core/database/
├── app_database.dart            94 行：open/close + 三条回调
├── schema/latest_schema.dart    全新安装建表
├── schema/asset_schema.dart     资产三表共享 DDL
└── migrations/                  migration_registry + v2..v7

features/backup/
├── data/models/                 backup_record / preview / restore_result
├── data/dao/backup_record_dao.dart
├── domain/backup_policy_registry.dart
└── domain/services/business_backup_service.dart
```

### 工具箱

`features/toolbox/{developer_tools|network_tools|security_tools}/{tool}/`
每个工具一个目录；旧的三合一页面文件保留为聚合导出（≤10 行），
路由与 moduleId 未变。

### 架构守卫

`test/architecture_guard_test.dart` 校验：core 不反向依赖、页面不直连数据库、
AI 不接触 MFA 密钥、统一入口不导出密钥 Provider、迁移版本齐全、
工具页面保持拆分状态。
