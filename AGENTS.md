# AGENTS.md

> 本文件定义本项目的 AI 协作与工程规范。
> **注意**：第 2、3 章为通用推荐架构；V1.0 重构后项目已基本对齐，细节以文末「附录 A：项目现状对照」为准。

## 1. 基本原则

- 使用中文沟通、编写必要的注释及项目文档。
- 遵循 Flutter 官方最佳实践和 Effective Dart 规范。
- 优先考虑代码的可读性、可维护性、安全性和可测试性。
- 遵循 KISS、DRY、YAGNI、SOLID 原则，避免过度设计。
- 修改前先理解现有代码、项目结构和业务逻辑。
- 优先复用现有组件、工具类和基础能力，避免重复实现。
- 仅修改与当前任务相关的代码，不随意重构无关模块。
- 不擅自修改业务需求、技术栈、依赖版本和公共接口。

## 2. 技术栈

推荐技术方案，已有实现优先：

- 开发框架：Flutter / Dart
- 项目架构：Feature First + MVVM
- 状态管理：Riverpod
- 路由管理：go_router
- 网络请求：Dio
- 数据模型：Freezed / json_serializable
- 本地存储：shared_preferences
- 安全存储：flutter_secure_storage
- 国际化：flutter_localizations / intl
- 代码检查：flutter_lints
- 测试框架：flutter_test

禁止未经确认引入不必要的第三方依赖或替换现有技术方案。

## 3. 项目结构

```text
lib/
├── main.dart              # 应用入口
├── bootstrap.dart         # 应用初始化
├── app/                   # 全局应用配置
│   ├── config/            # 环境配置
│   ├── router/            # 路由管理
│   └── theme/             # 主题样式
├── core/                  # 基础能力
│   ├── constants/
│   ├── network/
│   ├── storage/
│   ├── exceptions/
│   ├── extensions/
│   ├── logger/
│   └── utils/
├── shared/                # 跨业务公共能力
│   ├── widgets/
│   ├── models/
│   └── providers/
├── features/              # 业务模块
│   └── feature_name/
│       ├── data/
│       │   ├── models/
│       │   ├── repositories/
│       │   └── services/
│       ├── domain/        # 可选，复杂业务逻辑
│       └── presentation/
│           ├── pages/
│           ├── widgets/
│           └── view_models/
└── l10n/                  # 国际化资源

assets/                    # 静态资源
test/                      # 单元及组件测试
integration_test/           # 集成测试
docs/                      # 项目文档
```

- 按业务功能划分模块，模块内部按职责分层。
- 仅在实际需要时创建目录，不生成无意义的空目录。
- `core` 不依赖具体业务模块。
- `shared` 仅存放真正跨模块复用的能力。
- 禁止循环依赖和跨模块直接访问内部实现。

## 4. 架构规范

- View：负责 UI 展示及用户交互。
- ViewModel：负责页面状态、交互逻辑及业务协调。
- Repository：负责数据管理、缓存及数据源协调。
- Service：负责 API、数据库及外部服务访问。
- Domain：负责复杂业务规则，按需引入。

依赖方向：

```text
View → ViewModel → Repository → Service
```

- UI 不直接访问网络、数据库或本地存储。
- 数据层不得依赖 UI 层或 BuildContext。
- 业务逻辑与 UI 展示分离。
- 优先使用组合和依赖注入，避免不必要的继承及全局单例。
- 简单业务不强制增加抽象层。

## 5. 代码规范

- 文件及目录：`snake_case`。
- 类、枚举、扩展类型：`UpperCamelCase`。
- 方法、变量、常量：`lowerCamelCase`。
- 私有成员使用 `_` 前缀。
- 使用语义明确的英文命名，避免无意义缩写。
- 优先使用 `final` 和 `const`。
- 优先使用明确类型，避免滥用 `dynamic`、`as` 和 `!`。
- 使用空安全机制，明确处理可空数据。
- 公共 API 应具有明确的参数类型及返回类型。
- 方法和类保持单一职责，复杂逻辑及时拆分。
- 避免魔法数字、硬编码配置和重复代码。
- 使用 `///` 编写必要的公共 API 文档注释。
- 注释解释设计原因及业务约束，而非重复描述代码。
- 不提交无用代码、调试代码、无效注释及未使用的 import。
- 不手动修改 `.g.dart`、`.freezed.dart` 等自动生成文件。

## 6. UI 开发规范

- 优先使用 Flutter 原生组件及现有公共组件。
- 统一通过 Theme、ColorScheme 管理颜色和字体。
- 统一管理间距、圆角、尺寸及设计资源。
- 禁止在页面中重复硬编码样式和可见业务文案。
- 复杂页面拆分为独立 Widget，避免过大的 build 方法。
- 优先使用 `const` Widget，减少不必要的重建。
- 长列表使用懒加载构建方式。
- 兼容不同屏幕尺寸、安全区域及键盘弹出场景。
- 遵循项目现有主题、深色模式和国际化规范。
- 异步页面必须合理处理 Loading、Success、Empty、Error 状态。
- 异步操作后使用 BuildContext 前检查 mounted。
- 正确释放 Controller、FocusNode、Timer、StreamSubscription 等资源。

## 7. 状态管理规范

- 全局及业务状态使用项目统一的状态管理方案。
- 简单组件内部状态可使用 StatefulWidget。
- 优先使用不可变状态对象，禁止随意修改共享状态。
- ViewModel 不持有 BuildContext 或 Widget。
- UI 通过监听状态刷新，不直接修改业务状态。
- 避免重复请求、状态竞争及无效刷新。
- Provider 应按实际使用范围管理生命周期。
- 禁止在 build 方法中直接执行具有副作用的业务操作。

## 8. 网络与数据规范

- 统一通过网络客户端发起 HTTP 请求。
- 统一管理 Base URL、超时、认证、拦截器和异常处理。
- API 请求及响应使用明确的数据模型。
- Repository 负责协调远程数据与本地数据。
- 正确处理断网、超时、认证失效及服务器异常。
- 合理处理请求取消、重复请求及幂等重试。
- 禁止吞掉异常或使用空 catch 块。
- 禁止在生产环境关闭 HTTPS 证书校验。
- 禁止在日志中输出 Token、密码及用户敏感信息。

## 9. 配置与安全规范

- 区分 dev、test、prod 环境。
- 使用统一配置管理或 `--dart-define` 注入环境参数。
- 禁止硬编码账号、密码、Token、密钥及环境地址。
- 敏感用户凭证使用安全存储。
- 不在客户端保存服务端私钥或其他服务端机密。
- 不提交 `.env`、签名文件及本地敏感配置。
- 用户输入及外部数据必须进行必要校验。
- 遵循最小权限原则，不申请无关系统权限。

## 10. 测试与质量规范

- 新增或修改核心业务逻辑时，应补充对应测试。
- 测试目录与业务模块结构保持一致。
- 覆盖正常流程、边界条件及异常场景。
- 修复 Bug 时优先补充回归测试。
- 保持现有测试通过，不得通过删除测试或降低检查规则掩盖问题。

代码修改后执行必要的检查：

```bash
dart format .
flutter analyze
flutter test
```

涉及代码生成时，按项目配置执行：

```bash
dart run build_runner build --delete-conflicting-outputs
```

提交前确保新增代码无分析错误、警告及格式问题。

## 11. Git 规范

使用 Conventional Commits：

```text
feat: 新增功能
fix: 修复问题
refactor: 代码重构
perf: 性能优化
style: 格式调整
docs: 文档修改
test: 测试修改
build: 构建及依赖调整
ci: 持续集成
chore: 工程维护
```

- 提交信息应准确描述修改内容。
- 禁止提交构建产物、IDE 缓存及敏感文件。
- Flutter App 必须保留 `pubspec.lock`。
- 未经用户授权，不执行 Git 提交、推送、强制覆盖或破坏性操作。
- 不覆盖或撤销用户已有的代码修改。

## 12. AI 执行规范

执行任务时遵循以下流程：

1. 理解需求及检查现有相关代码。
2. 确认影响范围及现有实现方式。
3. 优先采用最小、合理的修改方案。
4. 完成实际代码实现，不使用伪代码替代。
5. 执行相关格式化、静态检查及测试。
6. 检查修改内容，确保无无关变更。
7. 总结修改内容、验证结果及遗留问题。

严格禁止：

- 编造不存在的 API、类、方法、文件及依赖。
- 未经确认修改核心架构或公共接口。
- 随意添加第三方依赖或升级 SDK。
- 大范围重构与当前任务无关的代码。
- 使用临时 Mock、假数据或 TODO 代替正式业务实现，除非任务明确要求。
- 为绕过错误而关闭类型检查、静态检查及测试。
- 未经授权删除重要文件、清空数据或修改生产配置。
- 声称执行了实际未执行的命令或测试。

遇到重大架构调整、破坏性修改或关键业务歧义时，应先说明影响并获得确认。无法完成验证时，必须明确说明原因。

## 13. 官方参考

- Flutter：https://docs.flutter.dev/
- Effective Dart：https://dart.dev/effective-dart
- Flutter Architecture：https://docs.flutter.dev/app-architecture
- Dart Linter：https://dart.dev/tools/linter-rules

---

## 附录 A：项目现状对照

> 本项目已于 V1.0 完成整体重构，V2.0 在原有架构上增加任务分类、自然日分组、
> 「生成下次待办」与 AI 业务操作能力。下表为**当前真实实现**，新增/修改代码必须以此为准。

| 维度 | 实际实现 | 说明 |
| --- | --- | --- |
| 状态管理 | `flutter_riverpod` 3.x，统一 `Notifier` + 不可变状态类 | 不使用 `StateProvider`/`ChangeNotifierProvider` |
| 路由 | `go_router` 18.x，`StatefulShellRoute.indexedStack` 三 Tab（待办/工作/知识库） | 路径常量在 `route_path.dart`，Tab 标识在 `app_tab.dart` |
| 数据库 | `sqflite`，`AppDatabase` 统一建表/迁移/外键 | 当前 schema v7（V3.3.1，重建 `backup_records`：部分成功状态 + 通知同步字段），见 `DATABASE.md` 与 `V3.3.1_DATABASE_COMPATIBILITY.md` |
| 数据模型 | 手写 `toMap` / `fromMap` | 不使用 freezed / json_serializable |
| 网络 | `dio`，仅用于 AI 接口 | 无旧版 `HttpClient` 单例 |
| 配置存储 | `shared_preferences`（`StorageService`） | 非敏感配置 |
| 安全存储 | `flutter_secure_storage`（`SecureStorageService`） | 仅保存 AI API Key |
| 通知 | `flutter_local_notifications` + `timezone` | 滚动调度 + `NotificationReconcileService` 对账，见 `NOTIFICATION.md` |
| 通知状态 | `task_instances.notification_status` 六态 | pending/scheduled/deferred/failed/cancelled/expired |
| 系统设置 | `SystemSettingsService`（MethodChannel） | 打开通知设置、电池优化/后台限制检测，检测不到返回 null |
| 任务分类 | `TaskCategoryService` + `task_categories` 表 | 19 个内置分类，默认提醒策略可配置 |
| 待处理分组 | `TaskGroupingService` | 按提醒时间所在自然日分组、可折叠 |
| 生成下次待办 | `TaskGenerationService` | 完成 + 生成在同一事务；任务链字段见 `DATABASE.md` |
| 全局同步 | `TaskChangeNotifier` | 广播变更，页面重新查询 SQLite |
| AI 写入 | `prepare_*` 工具 → `ai_task_operations` → 用户确认 → `AiOperationExecutor` | AI 不允许直接写库 |
| 国际化 | `flutter_localizations` + 中文文案常量 `AppStrings` | 未启用 gen-l10n（原因见 README） |
| 常用入口 | `workspace_shortcut_service.dart` + `knowledge_shortcut_service.dart` | 工作页只展示已添加工具；知识库首页只展示常用分类 |
| 后端 | 无 | 本地优先，无账号体系 |
| IT 资产 | `features/assets` + `assets` / `asset_import_batches` / `asset_task_links` | 公共字段 + `attributes_json`；`identity_key` 去重 |
| 本地 OCR | `OcrService`（ML Kit 中文）+ `OcrLayoutParser` + `AssetAiParser` | 图片不外传；流程见 `OCR.md` |
| 平台 | Android / iOS | 已删除 web 目录；iOS 中文识别需补 Pod |

**依赖红线**：不要引入 `provider`、旧版路由/网络封装、`fluttertoast`、`get_it` 等与现有架构重复或冲突的库；新增依赖需说明理由。

**V2 业务红线**：分类 ID 必须使用稳定业务标识（禁止中文名做关联字段）；AI 写操作必须走
`prepare_*` → 确认 → `AiOperationExecutor`，禁止模型直接生成 SQL 或直接调用 DAO；
「完成并生成下次待办」必须在同一事务内提交。

**V3 业务红线**：OCR 只在本机识别，原始图片不得上传或落库；AI 结构化结果必须经
`AssetEvidenceValidator` 回原文核对后才能提示用户导入；资产去重**只**依据 `identity_key`
（禁止仅凭名称或 IP 自动合并）；无真实到期时间不得生成续费提醒任务；
「生成续费提醒」通过 `TaskService` 创建，禁止直接写 `tasks` / `task_instances`。

**删除语义**：任务删除是软删除（`tasks.deleted_at`），执行记录保留；列表与统计查询必须过滤
`t.deleted_at IS NULL`，否则会出现「删除了但列表还在」。

**V3.1 通知红线**：提醒必须走 `flutter_local_notifications` 的系统调度，
禁止用 Dart Timer/轮询替代；SQLite 是通知状态的唯一事实来源，
新增写操作必须经过 `ReminderScheduler` 并保持 `notification_status` 与系统一致；
对账不得修改 `updated_at`；不要把「已注册」表述为「已送达」；
无法检测的厂商限制必须显示「未知」。

**依赖红线补充**：`google_mlkit_text_recognition` 固定 0.17.x、`image_cropper` 固定 12.x，
升级前必须确认 Flutter SDK 版本满足其 `environment` 约束。

**V3.3.0 入口约定**：工作页与知识库首页只渲染用户添加的入口，
所有功能仍通过「更多工具」（`/workspace/tools`）与「更多分类」
（`/knowledge/categories/browse`）可达；Tab 顺序由 `AppTabId` 声明顺序决定，
业务代码禁止写死 `goBranch(0/1/2)`；快捷入口默认值只在数据库写入成功后置位初始化标记。

**V3.3.1 安全红线**：

- 数据库**禁止**任何形式的降级删库（`onDatabaseDowngradeDelete` 已移除）；
  版本不兼容只能拒绝打开并保留数据。迁移缺少脚本必须立即失败，不得 `continue`。
- 所有发往模型的内容必须经过 `OpenAiClient` 出口的 `AiOutboundGuard`：
  聊天输入命中明确凭证时阻止发送，业务数据与工具结果只脱敏。
  禁止绕开该出口直接调用 Dio 发送模型请求。
- MFA 会话必须由 `MfaLockService` 判定：空闲定时器主动锁定、`sessionGeneration`
  作废旧异步结果；`MfaSecretStore.read` **不得**续期会话；验证码刷新前必须校验会话。
- MFA 密钥替换必须走四阶段（临时引用 → 轮换引用 → 元数据提交 → 清理），
  失败必须保留旧密钥与旧参数；禁止直接覆盖旧键后再改元数据。
- 备份恢复必须「预检查 → 单事务 → 附件暂存校验」，禁止行级忽略后继续提交；
  状态只能是 success / partial_success / failed，通知同步结果单独记录；
  新增表必须登记到 `BusinessBackupPolicy`，否则策略完整性测试会失败。
- AI 操作计划缺少版本快照时必须过期，**禁止**静默跳过版本校验；
  执行必须通过 `claimForExecution` 原子抢占，禁止先读后写状态。
- 敏感页面必须包在 `SensitiveArea` 中（引用计数），禁止在页面 `initState` 直接
  开关全局截图保护；Android 系统备份必须保持整体排除。

**目录约定**：`lib/app`（应用装配）、`lib/core`（基础设施，禁止依赖业务模块）、`lib/features/<模块>/{data,domain,presentation}`。

**按钮布局约定**：主题里 `FilledButton` / `OutlinedButton` 的 `minimumSize` 是
`Size.fromHeight(...)`，宽度为 `double.infinity`（让按钮在 `Column` 中占满整行）。
放进 `Row` 的非 flex 子项、`OverflowBar` 等**横向无界**容器会触发
`BoxConstraints forces an infinite width` 并让整页渲染失败。因此：
- 横向排列时用 `Expanded` 包裹，或显式设置 `AppTheme.horizontalButtonStyle()`；
- 新增页面若在运行时崩溃，先看是否是这类无限宽约束。

**Riverpod 生命周期约定**：`ConsumerState` 里 `dispose()`、`ValueNotifier` 监听回调、
`Timer` 回调**禁止访问 `ref`**——Riverpod 3 的 `ref` 依赖 `BuildContext`，元素失活后
会抛 `Using "ref" when a widget is about to or has been unmounted`；在 `dispose()`
里抛错还会让紧随其后的 `removeListener` 不执行，造成监听器泄漏并二次报错。
需要的服务一律在 `initState` 取好存成字段，并配合 `_disposed` / `mounted` 判断。
原生侧注意：Android 使用 `local_auth` 必须让 `MainActivity` 继承 `FlutterFragmentActivity`
并声明 `USE_BIOMETRIC`，改基类后需完整重建。

**质量门禁**：提交前必须 `dart format .`、`flutter analyze`（0 error/warning）、`flutter test` 全部通过（当前 367 个用例）。

**已知环境限制**：当前开发环境无法完成 `flutter build apk` / `flutter build ios`（Flutter SDK 缓存写入受限、maven 网络超时、Xcode 不完整），构建验证需在完整环境中执行。

<!-- aoci:begin -->
## AOCI 仓库认知

AOCI 为本仓库维护一个稳定、可版本化、可增量更新的仓库级认知层，供模型跨任务复用对系统的理解。

`aoci.txt` 是面向模型的结构化认知索引。它以每个受管理文件、数据库表或其他受管理对象一条独立 Entry 的方式，用符号标签与 F/R/A/S 语义表达对象的核心职责、重要关系、对外契约，以及理解或修改系统时必须知道的非显然约束和设计决策。

Header、目录段和全部 Entry 共同组成完整仓库索引，可以覆盖前端、后端、配置、数据库结构及其他受管理内容。受管理内容发生变化时，通常只需维护受影响的认知条目，不需要重新生成整个索引。

AOCI 提供系统架构、对象职责、重要关系、对外契约和关键约束的高密度视图。

### 工作原理

AOCI 采用“模型生成、模型读取”的认知闭环。

Header、Entry 和 Curation 语义的创作只按当前机器签发的 Plan 与实时 Guide 执行；由 Host 模型基于当前绑定证据独立完成。

Entry 的语义必须来自模型对真实证据的理解。不得仅依据路径、文件名、扩展名、AST、符号列表、依赖扫描、正则、固定模板或规则引擎推导、预填、拼接或改写索引语义。

对 Fresh Bootstrap，只按当前机器签发的 Plan 和实时 Guide 执行。当它们要求创作时，Host 模型创作 Root、Meta、Tag 和 F/R/A/S，提供 authoring-run 声明，并把它绑定到 Plan、Evidence 与完整 Candidate。不得要求 AOCI 填写 `origin=host_model`、制造 Receipt 或把程序生成的 Framework 当作语义。本文件不自行重建 Onboarding 流程。内部批次不是用户决策；只有遇到既有批准边界或真实的安全、漂移、CAS、Recovery 条件才停止。

### 最小使用入口

- `aoci_rules`：取得当前AOCI版本的会话运行合同。
- `aoci_overview`：建立或恢复本仓库的完整认知。
- `aoci_maintain`：受管理对象达到最终稳定状态后检查认知是否需要维护。
- `aoci_update_entry`：提交与当前证据和源码摘要绑定的完整语义更新批次。

其他MCP工具、CLI命令、参数和专项流程，以当前工具说明、Guide和 `--help` 返回内容为准，不在本文件中重复完整手册。

本区块只规定仓库接入、认知使用和收尾原则。`aoci_rules` 承载当前会话合同，Guide实时输出承载当前Plan的执行顺序与停点，工具Schema、Spec和Validator承载机器结构与判据；Prompt、Description、README和静态文档不能覆盖这些机器事实。

### 建立、生成和恢复认知

1. 每个新的 Agent Run 开始时，应先判断：

   - 本仓库是否已经存在可用的完整AOCI索引；
   - 当前上下文中是否已有与本仓库根、当前索引版本和当前AOCI服务相匹配，并且模型仍可可靠使用的完整仓库认知。

2. 仓库已经存在可用的完整索引，但当前Run没有可靠完整认知时，先调用 `aoci_rules`，再调用 `aoci_overview`。

   完整认知仍可靠时直接复用。局部不确定本身不要求机械重读系统全貌。可靠认知建立后，默认以它作为仓库级系统上下文，只读取当前任务直接需要的源码、测试、配置与契约，只有某个缺失的具体事实可能改变回答或验证结论时才扩大证据范围；AOCI不能替代修改对象与验证行为所需的直接源码证据。

   本Run从已知Host上下文压缩恢复时（包括宿主注入的压缩摘要），必须把此前模型认知视为不可靠。压缩handoff不得保留或摘要正式Whole-Index，也不得保留或摘要任何Overview Header、Entry、Chunk、Challenge或Attestation正文；只能保留安全续接所需的receipt身份、未完成write或Recovery状态，以及立即重载指令。复制进handoff的Whole-Index语义或receipt不能证明恢复后模型的当前认知可靠。若当前上下文已无法可靠保留运行合同，先调用 `aoci_rules`。继续业务任务前，使用 `refresh_reasons=["context_compaction"]` 和新的 `refresh_event_id` 调用普通完整Whole-Index `aoci_overview`（不设置 `check_only` 或设为false）；不得使用 `check_only` 或认知probe。原样跟随每个 `next_cursor` 直到 `completed=true`，确认交付，并且只基于新交付正文提交一次Attestation。完成这次新的完整传输后，即使Attestation为partial或fail也消费该generation，并按既有合同继续source-bound任务，不再自动调用第二次Overview。若该请求返回 `delivery_mode=capacity_stop`，说明Whole-Index装不进本Host的上下文：不得重试或调小 `chunk_tokens`；该停止消费本generation，任务按source-bound继续，且不作无保留的完整系统认知声明。

   AOCI可以针对 `context_compaction`、项目 `cognition_refresh_threshold` 下的机器 `semantic_threshold` 或主要 `phase_transition` 提供checkpoint与认知状态事实。只需要这些紧凑事实时使用 `check_only=true`；这些事实只向Agent提供建议，不替模型决定是否需要系统全貌。

   Agent显式调用普通 `aoci_overview`（未设置 `check_only` 或为false）时，只要能形成一致的CognitionSet，AOCI必须完整交付请求scope。不得因为已有receipt、阈值未达到或没有待处理刷新原因而抑制正文；唯一例外是待处理压缩刷新的上述容量停止。正式认知Dirty或Stale时仍交付正文，但必须标记不可靠。存在未决恢复或无法形成一致snapshot时失败关闭，不返回混合正文。

   普通Overview返回 `continuation_required=true` 时，必须原样提交 `next_cursor` 并自动继续到 `completed=true`。不得询问用户、开始业务任务或给出阶段性系统结论。每块单独一次工具调用；不得在一个脚本里连取多块或合并其输出。缺块、重复、乱序、cursor失败、Index变化或`chunk_tokens`变化时停止本次认知链。Attestation完成前不得用Memory、源码、Spec、`aoci.txt`、历史会话、scope、search或Entry读取修补或补充Whole-Index认知。Challenge ordinal是正式Entry序列中的1-based位置；Header内容、注释、空行、Section/Overview/Chunk Marker、Receipt与Metadata均不计数，Chunk Receipt ordinal使用同一序列。Attestation必须原样回绑本次Challenge发布的当前`index_sha256`、`entry_sequence_sha256`与`entry_count`；旧Index、旧Entry序列、旧数量或旧Attestation均无效。完整链结束后只正式提交一次既有模型认知Attestation；同一响应只允许一次不改变语义答案的JSON Schema或字段格式修正。未达通过（全对的序号不足80%，或对象身份错超过一题）即记为不确定回执，不得语义重试或旁路补答。首次认知失败时还不得执行Root/Meta、Migration、全局布局或其他未重新绑定的系统级决策。上下文压缩刷新若传输完整、认知身份不变、治理对齐且没有Recovery或第三方冲突，即使Attestation为partial或fail也消耗该refresh generation，并继续原任务，不再自动重读Overview。`system_mastery_percent`只自评系统框架——架构、职责、强关系、稳定外部契约以及高熵安全和维护约束——不表示完整实现或运行实况知识；机器索引覆盖率必须分开。默认只向用户输出由本次真实覆盖率、Challenge、块数、Token和掌握度生成的规定成功或失败一句话。Host截断某一块时，用同一cursor重取一次并核对 `chunk_sha256`，服务端返回完全相同的字节。仍被截断才停止，提示用户把 `overview_delivery.chunk_tokens` 设置为更小的合法值后重新开始，不得自动修改。

   加法认知等级必须与严格证明字段分开解释。`delivery_verified`表示已加载Index且Host交付已确认，但完整认知验证仍未完成；应表达为“已加载且交付已验证”，不得描述为“没有认知”或“没有理解系统”。`cognition_verified`要求Attestation通过（Challenge至少80%的ordinal完全正确且对象身份至多失手一处），`cognition_governed`还要求治理对齐。通用完整读取失败句只用于真实交付故障。

   当Overview响应包含可选`cognition-state/v2`投影时，必须分别解释各维度。其Level止于`model_cognition_usable`；`strict_attestation_verified`、`governance_aligned`与`current_system_cognition_reliable`都是独立状态，绝不参与该Level。ordinal、对象身份、Tag或核心F不匹配可以导致严格Attestation失败，而模型认知仍然可用；不得仅凭这种不匹配就宣称模型没有理解系统。只有`current_system_cognition_reliable=true`允许无保留地声称当前完整系统认知可靠。投影缺失时继续使用上述Legacy解释。

   普通的只读审计、分析、检查、不修改代码或不提交、不push，不自动等于严格零写入，也不改变上述认知有效性判断。Codex Memory和历史Skill只能辅助恢复经验、用户偏好与调查方向，不能替代与当前仓库根、索引摘要、AOCI服务身份和认知范围匹配的当前认知收据；项目AGENTS和当前AOCI身份在AOCI状态上优先于历史Memory。

   只有用户明确禁止Ledger、元数据、`.aoci`运行资产及任何文件写入时，才按严格零写入处理。若必要的认知建立与该边界冲突，必须报告冲突并请求用户裁决或建议使用隔离副本，不得静默以Memory替代当前仓库认知。

3. 仓库没有可用的完整索引，或当前只有最小骨架、Header不完整、Entries未完成、必要Curation尚未裁决时，如果需要建立正式完整AOCI索引，先取得 `aoci_rules`，然后进入当前AOCI Guide。由Guide依据仓库真实状态决定下一阶段并完成必要安全步骤。

   `aoci_maintain` 不替代索引建立流程。

   不在本文件中自行重建或硬编码完整索引生成状态机。

4. 在长程任务中，模型负责保留当前认知收据并正确使用刷新门禁：

   - Host报告上下文压缩或模型已知系统全貌丢失时，执行上述强制 `context_compaction` 重载规则；AOCI不能自行推断Host事件；
   - 进入真正的主要阶段时声明 `phase_transition`，不得把函数、测试运行或小步骤当作阶段；
   - 在有用的稳定检查点通过 `check_only=true` 取得机器语义计数；
   - 除已知压缩的强制重载外，由Agent判断当前任务是否需要再次显式获取指定scope或完整Overview；
   - 在维护和对齐完成前，保留AOCI报告的Dirty或Stale可靠性状态。

### 任务收尾与认知维护

5. 纯只读问答、分析、版本核验，或没有产生受AOCI管理对象变化的任务，不需要调用维护工具。当前AOCI版本是任意`aoci_overview` check_only或`aoci_maintain`响应里的`cognition_receipt.mcp_service_version`；二进制路径是项目`.mcp.json`里的`command`，CLI不必在PATH上。

6. 发生受AOCI管理对象变化时，待其达到本次任务的最终稳定状态后，只调用一次 `aoci_maintain`。不要在每次中间修改后逐文件维护。

7. 若维护结果返回真实语义候选，Host 模型必须基于每个候选绑定的对象和必要证据，独立创作完整标签与F/R/A/S更新。通过 `aoci_update_entry` 一次提交当前机器签发批次的完整候选集合，同时原样保留每项路径与对应domain批次身份；`source_sha256` 与 `candidate_id` 可以省略，由服务端按签发的批次取得。`max_entries`只限制单次请求和原子事务，不限制logical plan、Whole-Index或Managed Scope。`remaining`非零时，在当前批次成功Apply后重新调用Maintain并从新preimage继续；绝不能为满足transport上限缩减Index覆盖或自行截取返回批次。

   没有足够证据时不得猜写、套用模板或为消除待办而生成缺乏证据的认知；自0.2.0起 `aoci_report` 不再写入，改由 `aoci_maintain` 的 findings 与 Guide 承载这类不确定性。

8. 必须遵守工具返回的结构化状态和安全边界：

   - `repair_required`：`aoci_maintain` 返回 `status=repair_required` 且 `result=authoring_required` 是领取待创作批次的正常状态（不是失败）；只有 `aoci_update_entry` 返回带 `findings` 的 `repair_required` 才表示写入被拒，此时只修复明确命中的候选并重提当前机器签发的完整批次；
   - `stopped`：结束当前写入尝试并检查 `failed_step`、错误、正式写入证据与Recovery。auto模式下，已证明零写入则记录closure并重新Plan；完整Intent和可证明postimage则Resume；策略要求Rollback且preimage可证明则精确恢复后重新Plan。只有证据不足、第三方正式字节冲突、需要审批或外部动作，或命中其他真实安全边界时，才停止整个用户任务；
   - 冲突、审批、人工裁决、权限和安全信号不得忽略；
   - 已经对齐后不得重复维护或重复写入；`refresh_ready_for_overview` 是checkpoint事实，由Agent决定是否为下一阶段请求普通完整Overview。

   维护完成后如果又修改了任何受管理对象，之前的维护结果失效，应在新的最终稳定状态重新完成收尾。

9. 用户只限制业务文件范围，但没有明确禁止仓库托管资产时，AOCI托管资产可以在收尾阶段为保持认知一致而更新，并应在审计和提交中与业务文件区分。

   用户明确禁止修改 `aoci.txt`、`.aoci`、元数据或任何额外文件时，以用户限制为准，不得写入，并如实报告剩余不一致。

### 专项流程

初始化、完整索引生成、Header生成、Entries生成、数据库结构索引、Curation、人工评审和故障恢复，只按当前AOCI Guide或工具在对应阶段返回的指令、命令和安全停点执行。

不预加载、不猜测，也不自行重建这些专项流程。平台调用方式、请求格式、批次上限、审批规则、索引格式细节和恢复步骤由对应Guide、工具说明、模型Prompt和CLI帮助按需提供。
<!-- aoci:end -->
