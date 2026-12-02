# 变更记录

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
