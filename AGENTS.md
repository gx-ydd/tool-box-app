# AGENTS.md

> 本文件是**唯一**的全局开发约束，供 AI 编程工具与人类协作方共同遵守。
> 详细业务规则见 `docs/BUSINESS_RULES.md`，模块细节见 `docs/modules/`。
> 文末「AOCI 仓库认知」区块由 AOCI 工具维护，不要手动编辑。

## 1. 项目简介

**工具匣（ToolBox）**：本地优先的个人智能工具 App，无后端、无账号、数据全部留在本机。
包含：待办/周期提醒、IT 资产与 OCR 识别、MFA 验证器、知识库、开发运维工具箱、AI 助手。

## 2. 当前版本

- 应用版本：`3.4.2`（`AppConstants.appVersion`，名称「二次审计边界修复」）
- 应用标识：Android `applicationId` / `namespace` 与 iOS Bundle ID 均为
  `io.github.zgx.toolbox`（V3.4.0 起长期使用，见 `docs/PACKAGE_MIGRATION.md`）
- 数据库 schema：`7`（`AppConstants.databaseVersion`）
- 两者独立管理：改代码不等于改 schema，改 schema 必须走迁移流程。

## 3. 环境要求

| 项 | 值 |
| --- | --- |
| Flutter | 3.44.x（Dart 3.12.x） |
| 平台 | Android / iOS（无 web 目录） |
| 最低约束 | 见 `pubspec.yaml` 的 `environment` |

## 4. 技术栈（不要替换）

`flutter_riverpod` 3.x（Notifier + 不可变状态）、`go_router` 18、
`sqflite`（手写 `toMap`/`fromMap`，**不用** freezed/json_serializable）、
`dio`（仅 AI）、`flutter_local_notifications` + `timezone`、
`flutter_secure_storage`（仅 API Key）、`shared_preferences`（非敏感配置）、
`google_mlkit_text_recognition`（离线 OCR）、`local_auth`（MFA 解锁）。

> 依赖红线：`google_mlkit_text_recognition` 固定 0.17.x、`image_cropper` 固定 12.x。
> 不引入 provider / get_it / fluttertoast 等与现有架构重复的库。

## 5. 模块目录

见 `docs/MODULE_INDEX.md`（含每个模块的入口目录、主要服务、数据表、测试）。
快速定位：

| 需求关键词 | 去这里 |
| --- | --- |
| 待办、周期、提醒、分类 | `lib/features/tasks` |
| 通知调度、权限、对账 | `lib/features/tasks/domain/services` + `lib/core/services/notification_service.dart` |
| 资产、续费、OCR | `lib/features/assets` |
| MFA、TOTP、密钥 | `lib/features/authenticator` |
| 知识库、文档、分类、附件 | `lib/features/knowledge_base` |
| AI 对话、工具、操作计划 | `lib/features/ai_assistant` |
| 工具箱（JSON/SSL/DNS…） | `lib/features/toolbox` |
| 工作台入口 | `lib/features/workspace` |
| 备份恢复 | `lib/features/backup` |
| 数据库、迁移 | `lib/core/database` |
| 依赖装配 | `lib/app/providers` |

## 6. 架构依赖规则

```text
Presentation → Domain → Data
      ↘ App（装配）↙
        Core（基础设施，不依赖业务页面）
```

- **禁止** `core` import `features/` 的页面/服务。
  唯一例外：`core/database/schema/latest_schema.dart` 需要
  `features/tasks/data/models/builtin_categories.dart` 写入内置分类。
- **禁止** Widget 直接 `openDatabase`、拼 SQL、开事务、读 MFA 密钥、做加密备份。
- **禁止** Domain 层弹 Dialog / SnackBar，也不持有 `BuildContext`。
- **禁止**模块间循环 import；跨模块调用只走对方对外 Service。
- 同一业务数据只能有一个事实来源（例如任务状态只认 SQLite）。

这些约束由 `test/architecture_guard_test.dart` 守住。

## 7. Provider 规则

- 依赖装配集中在 `lib/app/providers/*.dart`，`app_providers.dart` 只做聚合导出。
- 一个服务只允许有一个 Provider；页面不得另建实例。
- 长生命周期（数据库、通知、全局配置、AI 会话、面板开合）保持非 `autoDispose`。
- MFA 解锁状态只在内存，不能因为 Provider 长期存活而绕过空闲锁定。
- 新增 Provider 前先搜 `lib/app/providers/`。清单见 `docs/PROVIDER_CATALOG.md`。

## 8. 数据库修改规则

- 只允许通过 `lib/core/database` 的既有路径修改结构。
- 新增表必须：① 在 `LatestSchema` 建表；② 新增迁移脚本；
  ③ 登记 `BusinessBackupPolicy`；④ 补迁移与备份完整性测试。
- 历史迁移脚本**不可变**（只能搬文件/改类名）。
- 禁止为「修代码 bug」而重建数据库；禁止修改已有主键值。
- 表与字段生命周期与备份归类见 `DATABASE.md`。
- MFA 密钥轮换必须写轮换日志（`mfa.rotation.v1.{accountId}`，只含引用与参数）：
  恢复旧密钥时必须同步恢复旧参数；无法确认一致性时标记 `error`，禁止标记 `active`。

## 9. 数据迁移规则

1. `AppConstants.databaseVersion` +1；
2. `lib/core/database/migrations/migration_vN.dart` 实现 `run`；
3. `MigrationRegistry` 登记 `N: MigrationVN.run`，并更新 `latestVersion`；
4. `LatestSchema` 同步（新装用户路径）；
5. 补 `test/database_migration_test.dart`（v1→最新）与相关 schema 测试。

缺少脚本会**立即失败**；降级安装会**拒绝打开**并保留数据。

## 10. 安全模块修改限制

- 明文密钥只能从 `MfaSecretStore` 取，且必须已通过 `MfaLockService` 校验。
- 会话时间必须区分 `authenticatedAt`（真实验证时间）与 `lastActivityAt`（用户操作时间）：
  `touch()` 只能更新活动时间，`hasFreshAuthentication` 只能依据认证时间；
  时长一律用单调时钟（`monotonicClock`）计算，禁止用 `DateTime.now()` 差值判断。
- 高风险操作（导出全部密钥）必须新鲜认证，并在读取期间校验 `sessionGeneration`，
  期间被锁定则丢弃已读明文。
- 密钥引用（`secret_ref`）不得随意更改；替换必须走四阶段补偿。
- 敏感页面必须包 `SensitiveArea`（隐藏 AI 悬浮、禁止截图）。
- 日志统一 `LoggerUtils`，禁止打印 Token/密钥/验证码/完整凭证。
- `test/mfa_*`、`test/ai_outbound_guard_test.dart` 的断言不得删除或放宽。

## 11. AI 敏感数据规则

- 唯一出站口 `OpenAiClient.complete`，内部强制 `AiOutboundGuard`；
  **禁止**新建 Dio 请求绕过它。
- `sanitizeMessages` 采用**字段白名单 + 递归检查**：`role` / `tool_call_id` /
  `id` / `name` / `type` 原样保留，`content`、`tool_calls[].function.arguments`、
  `function_call`、工具返回内容必须逐个脱敏；新增消息字段时先判断
  「是协议标识还是用户可见文本」。
- 结构化数据必须按**字段名 + 字段值**同时脱敏（`sanitizeJsonString`），
  禁止用字符串替换改 JSON（会把合法 JSON 改坏）；工具 schema 只脱敏
  `description`，禁止按字段名清空 `parameters`（那是参数名不是凭证值）。
- **结构化检查只有一套实现**（`_sanitizeJsonValue`）：普通聊天里的 JSON、
  Markdown 代码块、工具参数、工具返回、厂商扩展字段、Schema 的
  `default`/`examples` 都走同一条路径，禁止新增第二套脱敏逻辑。
- 协议标识字段只有「类型 + 形状 + 凭证特征」都通过才原样放行，
  不得只因字段名叫 `id`/`name` 就信任其内容（V3.4.2 / F02）。
- 用户输入命中凭证 → 阻止发送；业务数据/工具结果 → 脱敏后发送。
- 写入类操作必须 `prepare_*` → 用户确认 → `AiOperationExecutor`。
- 不注册 MFA 密钥读取工具；不把聊天历史混入 OCR 请求。

## 12. 任务通知规则

- 只用 `flutter_local_notifications` 系统调度，**禁止** Dart Timer 轮询替代。
- 写操作必须先提交事务，再经 `TaskNotificationCoordinator` 动通知。
- 通知 ID 复用前必须先取消旧闹钟。
- 对账必须区分**调度窗口**（`findPendingNotifications`）、
  **有效任务存在性**（`findOpenByIds`，按 payload 主键精确查询）与
  **已注册通知真实状态**（`findOverdueWithNotification`）；
  禁止用带 `limit` 的列表查询结果判断「任务是否还存在」。
- 通知文案（渠道名、按钮、正文、摘要）只能来自 ARB（`AppL10n.strings`），
  并在语言切换后由对账重排已注册通知；`channelId` 与通知 ID 不得改动。
- 不得改变提醒语义、渠道 ID、精确闹钟策略。
- 「已注册」不得表述为「已送达」。

## 13. 新增工具标准

1. `lib/features/toolbox/{developer_tools|network_tools|security_tools}/{tool}/`
2. `xxx_page.dart`（UI）+ `xxx_service.dart`（纯逻辑，无 Flutter 依赖）
3. `RoutePath` 新增常量 + `app_router.dart` 注册路由
4. `FeatureRegistry` 新增 `FeatureDescriptor`（**moduleId 必须稳定**）
5. 补测试（`test/toolbox_test.dart` 或独立文件）
6. 更新 `docs/MODULE_INDEX.md` 与 `docs/modules/TOOLBOX.md`

不需要修改工作页、工具列表或数据库。

## 14. 代码命名

`snake_case` 文件 / `UpperCamelCase` 类 / `lowerCamelCase` 成员；
禁止 `newXxx`、`xxxV2`、`tempManager`、`helperNew` 之类命名。
优先 `final`/`const`，避免 `dynamic`、`as`、`!`。
注释解释「为什么」与业务约束，不复述代码。

## 15. 测试

```bash
flutter test                                     # 全量（当前 659 例）
flutter test test/task_service_test.dart         # 单文件
flutter test --coverage                          # 覆盖率
```

- 新增核心逻辑必须补测试；修 bug 优先补回归测试。
- 禁止删除测试、放宽断言、`skip` 异常场景来获得通过。
- 测试替身：内存 SQLite（`test/helpers/test_env.dart`）、Fake 通知/HTTP/时钟。

## 16. 构建

```bash
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

> 本机环境无法完成 Android/iOS 构建（SDK 缓存写入受限、无 Xcode），
> 构建验证需在完整环境执行；不要声称已验证构建。

## 17. 禁止的危险操作

- `git reset --hard` / `git clean -fd` / 强制推送 / 删除他人分支。
- 未经授权提交或推送（本项目默认不自动 commit）。
- 删除或重建用户数据库、清空历史数据、修改包名/Bundle ID/签名/渠道 ID。
  （V3.4.0 的包名调整是用户明确授权的一次性变更，已完成；
  此后 `io.github.zgx.toolbox` 与签名、渠道 ID 一同视为不可随意改动。）
- 关闭 lint 规则、注释掉测试、用假数据替代真实实现。
- 声称执行了未执行的命令或测试。

## 18. 修改后的验收

1. `dart format .` 无差异；
2. `flutter analyze` 0 issue；
3. `flutter test` 全绿；
4. 涉及 schema 的改动跑迁移测试；
5. 涉及安全边界的改动跑 `ai_outbound_guard` / `mfa_*` 测试；
6. 更新 `CHANGELOG.md` 与相关模块文档。

## 19. AI 修改工作流（必须按顺序）

1. 读需求，确认涉及哪个模块（`docs/MODULE_INDEX.md`）。
2. 找到现有实现（先搜 `docs/SERVICE_CATALOG.md`，再搜代码）。
3. 检查是否已存在同类 Service / Provider / 工具。
4. 判断是否需要动数据表或接口。
5. 确定影响范围（调用方、测试、文档）。
6. 优先复用，其次扩展，最后才新增。
7. 做**最小必要**修改，不顺手重构无关代码。
8. 写/跑相关测试。
9. `dart analyze`。
10. 更新文档与 `CHANGELOG.md`。

禁止：不搜索就新建公共 Service；凭函数名猜实现；
不读实际表结构就写迁移；用 TODO 或空方法占位。

## 20. 国际化（V3.4.0）

1. 新增用户可见文案必须加到 `lib/l10n/app_en.arb` 与 `lib/l10n/app_zh.arb`，
   两份 Key 必须一致；Widget 用 `context.l10n.xxx`，服务层用 `AppL10n.strings.xxx`。
2. **禁止**在 Widget / 服务中硬编码中英文界面文字（技术标识、SQL、JSON 字段、
   命令示例、用户原始数据除外）。
3. **禁止**手工修改 `lib/l10n/generated/*`：改 ARB 后执行 `flutter gen-l10n`。
4. 带参数的文案必须用 ICU 占位符，并在英文 ARB 声明 `@key.placeholders`；
   不要用字符串拼接。
5. 新增工具必须在 `FeatureRegistry` 登记稳定 `moduleId`，
   并在 `feature_localization.dart` 补名称/描述本地化，缺一个测试就会失败。
6. 新增内置分类必须同时更新 `BuiltinCategories`、`TaskCategoryLocalization.seedNames`
   与 ARB；分类名只按稳定 ID 映射，**禁止**批量 UPDATE 数据库分类名称。
7. **禁止**把翻译文本当作业务标识：数据库枚举、AI Tool 名称、JSON 字段保持稳定英文。
8. **禁止**自动翻译用户内容（任务标题、自定义分类、文档、标签、资产名），
   也不得因语言切换改写历史快照。
9. **禁止**为界面国际化引入远程翻译 API 或新增状态管理库；
   应用内语言资源必须完整内置、支持离线切换。
10. 修改 `README.md` 必须同步 `README_CN.md`（版本号、包名、功能、安装方式、
    隐私说明、许可证、已知限制一致），反之亦然。
11. 语言相关改动后必须执行：`flutter gen-l10n` → `dart format .` →
    `flutter analyze` → `flutter test`，并跑 `test/l10n_resources_test.dart`
    与 `test/locale_resolution_test.dart`。
12. 语言解析只允许走 `LocaleResolver`，不要用 `locale == Locale('xx','YY')` 比较；
    不支持的语言回退英文，`zh_TW` 回退简体中文。
13. 时间/日期显示用 `DateTimeUtils`；`dateKey()` 与 `formatIsoLocal()` 是**技术格式**，
    不得改成随语言变化的格式。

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
