# 国际化（Internationalization）

> 适用于 V3.4.0 及以后。本文只描述**真实实现**，不描述计划中的能力。
> 相关约束同时写入了根目录 `AGENTS.md` 第 20 条。

## 1. 支持的 Locale

| Locale | 语言 | 说明 |
| --- | --- | --- |
| `en` | English | 模板语言，缺省回退 |
| `zh` | 简体中文 | 内容为简体中文 |

未支持：繁体中文、日语、韩语、法语、德语、西班牙语等。
`zh_TW` / `zh_HK` 会回退到 `zh`（简体），这是本次明确接受的策略；不声称支持繁体。

## 2. 技术方案

- Flutter 官方方案：`flutter_localizations` + `intl` + `gen_l10n`（ARB）。
- 生成配置见根目录 `l10n.yaml`：模板 `lib/l10n/app_en.arb`，
  输出 `lib/l10n/generated/`，类名 `AppLocalizations`，`nullable-getter: false`。
- 语言偏好用现有 Riverpod 管理（`lib/app/providers/locale_providers.dart`），
  未引入第二套状态管理。
- 持久化：`shared_preferences` 键 `app.locale`，取值 `system` / `en` / `zh`。
  该键只保存稳定标识，不保存显示名称。

## 3. 系统语言解析

实现：`lib/core/localization/locale_resolver.dart`。

规则：

1. 按系统语言列表**顺序**逐个匹配，只比较 `languageCode`；
2. `zh*` → `zh`（含 `zh_TW`、`zh_HK` 的简化回退）；
   `en*` → `en`；
3. 全部不匹配 → `en`；
4. 用户手动指定语言时优先于系统。

不使用 `locale == Locale('zh','CN')` 这类比较，否则 `zh_SG`、`zh_Hans_CN` 会被误判。

解析结果在 `MaterialApp.localeListResolutionCallback` 中同时写入
`AppL10n`（无 `BuildContext` 场景的文案来源），保证通知等后台场景与界面语言一致。
系统语言变化时该回调会再次触发。

## 4. 文案访问方式

| 场景 | 用法 | 原因 |
| --- | --- | --- |
| Widget | `context.l10n.xxx`（`core/localization/l10n_context.dart`） | 建立 `Localizations` 依赖，切换语言后自动重建 |
| 服务 / 通知 / 纯 Dart | `AppL10n.strings.xxx`（`core/localization/app_l10n.dart`） | 拿不到 `BuildContext`，回退当前生效语言 |
| 需要显式语言 | `lookupAppLocalizations(locale)` | 测试与工具脚本 |

**禁止**在 Widget 中使用 `AppL10n`：它不建立依赖，语言切换后界面不会重建。

## 5. 新增/修改文案

1. 在 `lib/l10n/app_en.arb` 增加 Key（lowerCamelCase，语义命名，禁止 `text1` / `titleNew`）。
2. 同步在 `lib/l10n/app_zh.arb` 增加同名 Key；两份文件 Key 必须完全一致。
3. 带参数的文案使用 ICU 占位符，并在英文 ARB 中声明 `@key.placeholders`：

```json
"taskItemCount": "{count, plural, =0{No tasks} =1{1 task} other{{count} tasks}}",
"@taskItemCount": { "placeholders": { "count": { "type": "int" } } }
```

4. 执行 `flutter gen-l10n`（构建时也会自动执行）。
5. **禁止**手工修改 `lib/l10n/generated/*`。

`test/l10n_resources_test.dart` 会校验：Key 对齐、值非空、英文资源不含中文、
工具与内置分类都有本地化映射。

## 6. 新增语言

1. 新增 `lib/l10n/app_<locale>.arb`，补齐与模板一致的 Key；
2. `locale_resolver.dart` 的 `match()` 与 `supportedLocales` 增加该语言；
3. `AppLocalePreference` 增加枚举项与显示名称（`languageXxx` Key）；
4. 设置页语言列表由 `AppLocalePreference.values` 自动渲染，无需改页面；
5. 补语言解析测试用例。

## 7. 系统内置分类本地化

实现：`lib/features/tasks/domain/services/task_category_localization.dart`。

- 数据库 `task_categories.name` 是**用户可编辑的业务数据**，还可能进入执行记录快照，
  因此**不做批量 UPDATE、不生成第二套分类记录**；
- 显示时按「稳定 ID + 种子名比对」决定：
  - `is_system = 1` 且名称仍等于种子中文名 → 按当前语言显示；
  - 用户改过名 → 保留用户名称；
  - 用户自建分类（`is_system = 0`）→ 永不翻译；
- 历史执行记录里的 `category_name_snapshot` 命中种子名时按当前语言显示，否则原样展示。

新增内置分类必须同时更新 `BuiltinCategories.build`、`seedNames` 映射与 ARB 资源，
`l10n_resources_test.dart` 会检查遗漏。

外键与业务关系不因语言变化，也不需要数据库迁移。

## 8. 功能注册表（FeatureRegistry）国际化

实现：`lib/core/registry/feature_localization.dart`。

- `moduleId` 是稳定业务标识，**永不随语言变化**（收藏、排序、使用统计、深链都依赖它）；
- 注册表里的 `name` / `description` 只作兜底（旧数据、日志、测试断言）；
- 界面统一用 `descriptor.displayName(l10n)` / `displayDescription(l10n)`；
- 工具搜索使用当前语言的名称与描述，关键词保留英文技术别名（`json`、`ssl`、`totp`…）；
- 切换语言后「我的工具」「更多工具」名称自动更新，收藏与排序不变。

## 9. 日期、时间与数字

实现：`lib/core/utils/date_time_utils.dart`。

- 中文：`2026年12月8日 星期二`；英文：`Dec 8, 2026 Tuesday`；
- 12/24 小时制跟随系统（`MediaQuery.alwaysUse24HourFormat` → `DateTimeUtils.use24HourFormat`），
  不按语言硬编码；
- 星期名称来自 ARB（`weekdayMonday`…），不依赖 intl 语言数据，
  因此服务层与单元测试无需 `initializeDateFormatting`；
- 技术键保持稳定：`DateTimeUtils.dateKey()` 固定 `yyyy-MM-dd`，
  用于分组折叠状态与去重；`formatIsoLocal()` 固定 ISO 文本，用于 AI 结构化字段；
- 金额使用实际货币代码，不随语言切换，也不做汇率换算。

**注意**：数据库存储的时间、时区、TOTP 计算不受任何显示格式影响。

## 10. 本地通知

- 通知标题、正文、按钮文案通过 `AppL10n.strings` 生成，使用**注册时刻**的生效语言；
- 用户创建的任务标题与描述保持原值，不翻译；
- 渠道 ID（`ops_task_reminder`）保持不变，避免用户已有通知偏好丢失；
- 切换语言不会批量重排已注册通知：只有新注册或对账修复时才会按新语言生成；
- 后台回调、冷启动不依赖已销毁的 `BuildContext`，语言来自启动时写入的 `AppL10n`，
  初始化失败时回退英文。

## 11. AI 语言策略

- 界面文案全部本地化；Tool Calling 名称、JSON Schema 字段、action、operationId、
  数据库字段与业务枚举**保持稳定英文标识**，不为中英文准备两套工具；
- 模型返回结构化业务数据后，由界面按当前语言渲染确认卡片；
- 用户明确要求某种语言时优先遵从；否则按用户输入语言回答；无法判断时用应用语言；
- 历史聊天与知识文档不因语言切换自动翻译；
- 国际化未削弱任何安全约束：出站过滤、MFA 隔离、知识库授权、写入确认、版本校验、
  Token 预算均保持不变。

## 12. 原生应用名称

- Android：`android/app/src/main/res/values/strings.xml`（ToolBox）与
  `values-zh-rCN/strings.xml`（工具匣），Manifest 使用 `@string/app_name`；
- iOS：`ios/Runner/en.lproj/InfoPlist.strings` 与 `zh-Hans.lproj/InfoPlist.strings`，
  同时本地化相机、相册、Face ID 用途说明；`CFBundleLocalizations` 声明 `en`、`zh-Hans`。

原生桌面名称跟随**系统/系统级应用语言设置**；应用内手动切换语言不会立即改变
Launcher 上的名称（Android/iOS 均如此，属平台行为）。

## 13. 测试要求

- `flutter gen-l10n` 必须成功，且 `untranslated_messages.json` 为空；
- `test/locale_resolution_test.dart`：语言解析表、偏好持久化、系统优先顺序；
- `test/l10n_resources_test.dart`：ARB Key 对齐、英文无中文、注册表与内置分类覆盖；
- Widget 测试使用 `test/helpers/l10n_test_env.dart` 注入
  `AppLocalizations.localizationsDelegates`（默认语言为 `zh`，需要验证英文时传 `en`）；
- 语言相关改动后必须执行：`flutter gen-l10n` → `dart format .` →
  `flutter analyze` → `flutter test`。

## 14. V3.4.0 已覆盖范围与后续工作

已国际化：

- 应用框架（底部导航、主壳、通知协调器提示、初始化失败页）
- 待办首页、工作页、更多工具、设置页（含语言设置）
- 功能注册表（27 个工具名称与描述、4 个分组）
- 19 个内置任务分类
- 日期/时间/星期/相对时间
- 通用弹窗、空态、错误态与部分业务提示

尚未覆盖（仍显示中文源码，属后续工作）：

- 资产 OCR 识别与预览页、资产详情
- MFA 列表/新增/编辑/备份页
- AI 聊天页内部文案、AI 配置页细节
- 知识库编辑/详情/分类管理/版本页
- 分类管理与提醒健康检查页剩余文案
- 各工具页面的字段标签与提示
- 服务层错误文案（部分仍是中文常量）

迁移方式统一为：把字面量替换为 `context.l10n.newKey`（或服务层的
`AppL10n.strings.newKey`），在 `app_en.arb` / `app_zh.arb` 同步补 Key，
然后跑 `flutter gen-l10n` 与 `flutter test`。

## 15. V3.4.1 进展

本次补齐（R08 / R09 / R05）：

- **MFA 加密备份页**：标题、独立备份说明、导出区、密码与确认密码、
  校验错误、导出确认弹窗与安全警告、导出成功、文件路径与复制、
  恢复区、文件信息、解密恢复、导入结果摘要，全部改为 ARB。
- **提醒健康检查页**：权限与系统限制、调度概览、可执行操作、
  精确闹钟按钮各状态、失败记录弹窗、所有 Toast 提示，全部改为 ARB。
- **通知层**：渠道名称/描述、三个操作按钮、测试通知、逾期汇总、
  提醒正文「计划时间」、对账摘要；语言切换后由对账重排窗口内通知
  （`notification.locale_tag` 记录上次注册语言）。
- **业务异常**：`AppException` 增加稳定 `code` / `params`，
  `userMessageOf` 按当前语言解析（`AppErrorMessages`）。已接入 AI 全部分支、
  数据库版本不兼容、通知初始化/调度、MFA 锁定与密钥缺失、MFA 导出二次验证。

守卫测试：`test/i18n_page_guard_test.dart` 会检查上述两个页面不再出现
硬编码中文界面文案（日志除外），并校验相关 ARB Key 在中英文资源中都存在。
新增页面若要纳入保护，把路径加入该测试的 `_guardedFiles`。

仍未覆盖（后续工作，与 V3.4.0 列表合并考虑）：

- 资产 OCR 识别与预览页、资产详情
- MFA 列表/新增/编辑页
- AI 聊天页内部文案、AI 配置页细节
- 知识库编辑/详情/分类管理/版本页
- 各工具页面的字段标签与提示
- 部分服务层错误文案（尚未携带 `code`，仍以中文 `message` 兜底）

### 语言切换对已注册通知的影响

本地通知由系统侧渲染，正文与按钮文字随注册时语言固定，**无法就地翻译**。
策略：`NotificationReconcileService` 在对账时比较
`notification.locale_tag` 与当前语言，不一致则在**同一轮内**取消并重新注册
窗口内的通知。这样既不会残留旧语言通知，也不会出现重复注册；
窗口外（超出 60 条）的记录保持 `pending`，进入窗口时按新语言注册。
