# 工具匣 V3.4.0 应用标识调整及国际化专项开发

## 一、版本定位

当前项目为 Flutter 开发的本地优先个人智能工具应用。

应用名称：

- 中文：工具匣
- 英文：ToolBox

本次版本定位：

- 版本号：3.4.0
- 版本名称：应用标识调整及国际化
- 英文版本名称：Application Identity and Internationalization

原计划V3.3.3性能及工程质量专项优化暂时搁置。

直接基于当前项目实际源码进行V3.4.0开发。

本次仅完成以下三项主要需求：

1. 修改应用包名。
2. 完善GitHub仓库中英文README。
3. 实现全应用国际化及系统语言自动适配。

本次不增加新的独立业务功能，不接入本地语音识别，不增加新的工具，不进行无关架构重构。

---

## 二、开发前置要求

开发前必须阅读实际存在的：

- AGENTS.md。
- README.md。
- ARCHITECTURE.md。
- DATABASE.md。
- SECURITY.md。
- CHANGELOG.md。
- docs/MODULE_INDEX.md。
- 当前项目实际源码。
- Android及iOS原生配置。
- pubspec.yaml。
- pubspec.lock。

遵守V3.3.1及V3.3.2已经建立的安全、架构、数据库及测试规范。

不得因为本次修改包名及国际化而破坏之前已经完成的安全修复及架构优化。

开发前检查：

```bash
git status
git branch --show-current
git rev-parse HEAD
flutter --version
flutter analyze
flutter test
```

记录开发前基线及测试结果。

建议建立独立开发分支：

```text
feature/v3.4.0-internationalization
```

禁止覆盖用户尚未提交的代码。

---

## 三、应用包名及标识修改

### 3.1 目标包名

当前Android应用包名：

```text
com.example.zodiac
```

修改为：

```text
io.github.zgx.toolbox
```

新的应用标识作为工具匣后续长期维护使用的正式标识。

本次包名修改为用户明确授权的操作，不再沿用之前版本禁止修改包名的约束。

但是不得擅自修改应用签名、安全存储加密方案及数据库结构。

### 3.2 Android配置修改

检查：

```text
android/app/build.gradle.kts
```

或者当前项目实际使用的：

```text
android/app/build.gradle
```

如果使用Kotlin DSL，目标配置为：

```kotlin
android {
    namespace = "io.github.zgx.toolbox"

    defaultConfig {
        applicationId = "io.github.zgx.toolbox"
    }
}
```

如果使用Groovy，根据实际语法进行修改。

同时检查：

- namespace。
- applicationId。
- applicationIdSuffix。
- testNamespace。
- testApplicationId。
- productFlavors。
- buildTypes。
- Manifest合并结果。

确保正式Release APK最终applicationId为：

```text
io.github.zgx.toolbox
```

不得仅修改Gradle中的applicationId而忽略其他原生代码。

### 3.3 Kotlin及Java源码迁移

检查旧目录：

```text
android/app/src/main/kotlin/com/example/zodiac/
```

将属于应用自身的Kotlin源码迁移至：

```text
android/app/src/main/kotlin/io/github/zgx/toolbox/
```

修改包声明：

```kotlin
package io.github.zgx.toolbox
```

如存在Java源码，同样调整对应目录及package声明。

重点检查实际存在的：

- MainActivity。
- Application类。
- MethodChannel实现。
- EventChannel实现。
- BroadcastReceiver。
- Service。
- WorkManager相关类。
- 通知处理类。
- 安全存储相关原生代码。
- MFA截图保护代码。
- 文件共享相关代码。
- 权限管理代码。

迁移完成后检查import、类名及原生组件注册关系。

不得修改第三方SDK自身的包名。

### 3.4 AndroidManifest检查

检查所有Manifest文件：

```text
android/app/src/main/AndroidManifest.xml
android/app/src/debug/AndroidManifest.xml
android/app/src/profile/AndroidManifest.xml
```

以及实际存在的其他构建变体Manifest。

重点检查：

- Activity类路径。
- Service类路径。
- Receiver类路径。
- ContentProvider类路径。
- FileProvider authorities。
- 自定义权限名称。
- Intent Filter。
- Deep Link。
- PendingIntent。
- 自定义广播Action。
- 应用内部跳转协议。

对于应用专属FileProvider authorities等标识，优先使用：

```xml
android:authorities="${applicationId}.fileprovider"
```

避免继续硬编码旧包名。

不得破坏已有系统通知、OCR、MFA、二维码扫描及文件分享能力。

### 3.5 MethodChannel及原生通信检查

检查Dart与Kotlin、Java、Swift之间的通信协议。

如果存在：

```text
com.example.zodiac/security
com.example.zodiac/notifications
```

需要判断其是否属于应用自身的内部通信标识。

如需修改为新命名空间，必须同时修改Dart端及原生端。

禁止只修改一端导致：

- MissingPluginException。
- PlatformException。
- 原生权限申请失效。
- MFA截图保护失效。
- 通知授权按钮无响应。

对于需要保持兼容的内部协议，可以保留原协议名称并在文档中说明。

不能简单将所有包含旧包名的字符串无条件替换。

### 3.6 Flutter项目内部名称

检查pubspec.yaml中的Dart package name。

注意区分：

- Android applicationId。
- Android namespace。
- iOS Bundle Identifier。
- Dart package name。
- GitHub仓库名称。
- 用户可见应用名称。

本次主要修改应用标识。

不要求无条件修改Dart package name。

如果当前Dart package name为zodiac，且需要统一为toolbox，必须完整评估：

- package:zodiac/...引用。
- 测试文件。
- 代码生成文件。
- 构建脚本。
- CI配置。
- 模块文档。
- 生成代码。

未经必要性评估，不进行全项目Dart package重命名。

### 3.7 iOS Bundle Identifier

如果项目实际支持iOS，检查：

```text
ios/Runner.xcodeproj/project.pbxproj
ios/Runner/Info.plist
ios/Runner/*.entitlements
```

建议将主应用Bundle Identifier统一为：

```text
io.github.zgx.toolbox
```

同时检查：

- PRODUCT_BUNDLE_IDENTIFIER。
- Debug配置。
- Profile配置。
- Release配置。
- RunnerTests。
- 实际存在的Extension或其他Target。
- URL Types。
- Keychain Access Groups。
- App Groups。
- Provisioning Profile。
- Associated Domains。

iOS测试Target使用独立且合法的Bundle Identifier。

不得将所有Target的Bundle Identifier修改为相同值。

如果存在已发布的iOS应用、历史签名或Keychain共享配置，必须先记录兼容风险。

不得擅自修改Apple开发者账号、签名证书或Provisioning Profile。

缺少macOS及Xcode环境时，完成能够安全确认的配置检查，并明确记录尚未验证的内容。

### 3.8 其他平台检查

如果项目实际支持Windows、macOS、Linux或Web，检查是否存在旧品牌名称及应用标识。

仅修改与当前应用标识及用户可见品牌直接相关的配置。

不要求本次扩展新的平台支持。

### 3.9 全项目旧标识检查

完成修改后，全局搜索：

```text
com.example.zodiac
```

检查所有剩余匹配项。

允许保留：

- 历史CHANGELOG。
- 旧版本迁移说明。
- 历史审计文档。
- 明确保留的兼容协议。
- 测试中用于模拟旧版本的配置。

不允许在当前正式运行配置中无意保留旧应用标识。

输出旧标识剩余位置及保留原因。

---

## 四、包名变更后的数据迁移及安全保护

### 4.1 重要说明

Android applicationId修改后，新版本将被系统识别为另一个应用。

不能直接覆盖安装旧包名应用。

新应用无法直接读取旧应用私有目录中的：

- SQLite数据库。
- SharedPreferences。
- Secure Storage。
- MFA密钥。
- AI API Key。
- 知识库附件。
- OCR历史文件。
- 用户配置。

iOS Bundle Identifier变化也可能影响应用沙盒、Keychain访问及升级兼容性。

必须明确这一变化，不允许宣称修改包名后历史数据能够自动保留。

### 4.2 数据迁移原则

优先使用项目已有备份及恢复能力进行迁移。

不新增复杂的跨应用数据迁移服务。

不通过Root权限、共享UID或其他方式绕过系统应用沙盒。

不导出明文MFA密钥。

不复制设备绑定的安全存储密文冒充可恢复备份。

### 4.3 推荐迁移流程

旧应用：

1. 确认当前任务及资产数据完整。
2. 导出普通业务加密备份。
3. 导出独立MFA加密备份。
4. 确认备份文件已经保存至用户能够访问的位置。
5. 确认备份密码可用。
6. 暂时保留旧应用。

新应用：

1. 安装新包名版本。
2. 初始化新应用数据库。
3. 导入普通业务备份。
4. 导入独立MFA加密备份。
5. 重新配置AI服务及API Key。
6. 重新申请通知权限。
7. 重新申请精确闹钟权限。
8. 重新建立任务通知调度。
9. 验证任务、资产、知识文档、附件及MFA账号。
10. 确认新旧应用不会继续产生重复提醒。

只有用户确认新应用数据完整后，才建议卸载旧应用。

禁止自动卸载旧应用。

### 4.4 备份兼容性

必须检查现有备份逻辑是否将包名作为：

- 备份格式标识。
- 加密密钥派生参数。
- 文件完整性校验参数。
- 备份来源校验条件。
- 应用身份校验条件。
- 文件存储路径。

如果存在相关依赖，需要兼容旧包名生成的合法备份。

不能因为新应用包名变化导致旧备份无法恢复。

必须继续保留：

- 历史备份格式版本。
- 加密算法兼容性。
- KDF参数读取方式。
- 数据表及字段兼容性。
- 附件相对路径。
- MFA密钥导入能力。

使用合成测试数据实际验证旧应用备份能够恢复至新应用。

如现有备份机制仍存在严重缺陷，应先修复影响本次迁移的阻塞问题。

### 4.5 通知及系统权限迁移

新应用需要重新建立：

- 通知权限。
- 精确闹钟权限。
- 通知渠道。
- 通知调度。
- 相机权限。
- 相册权限。
- 生物识别使用状态。
- 文件访问权限。

保留现有通知渠道ID的业务语义。

恢复业务数据后，必须根据真实系统权限重新检查和注册通知。

不能直接沿用旧应用的scheduled状态。

旧应用的通知需要通过旧应用或用户系统设置进行处理。

新应用不得尝试未经授权取消其他应用的通知。

### 4.6 应用签名

检查当前Release签名配置。

本次包名修改不代表自动完成正式签名建设。

不得：

- 自动创建生产签名并将密码写入源码。
- 提交keystore私钥。
- 将签名密码写入README。
- 将签名配置泄露至CI日志。
- 未经用户确认擅自修改签名策略。

如果当前仍使用Debug签名，应在版本报告中明确说明。

在正式发布前，单独确认长期使用的签名方案，避免后续无法正常升级。

---

## 五、仓库README国际化

### 5.1 文档名称

项目根目录统一维护：

```text
README.md
README_CN.md
```

README.md：

- 默认英文文档。
- 作为GitHub仓库首页主要介绍。
- 面向国际用户及开发者。

README_CN.md：

- 简体中文文档。
- 面向中文用户及开发者。
- 内容与英文README保持一致。

### 5.2 双语言切换链接

英文README顶部：

```markdown
English | [简体中文](README_CN.md)
```

中文README顶部：

```markdown
[English](README.md) | 简体中文
```

两个链接必须能够通过GitHub相对路径正常访问。

### 5.3 英文README标题

建议：

```markdown
# ToolBox
```

英文简介：

ToolBox is a local-first personal productivity and utility application built with Flutter. It combines task management, IT asset management, a knowledge base, offline OCR, a TOTP authenticator, AI assistance, and practical developer and network tools.
```

以上简介需要根据当前真实已实现功能进行调整。

不得将尚未实现的功能写成已支持。

### 5.4 中文README标题

建议：

```markdown
# 工具匣（ToolBox）
```

中文简介：

工具匣是一款基于Flutter开发的本地优先个人效率及实用工具应用，集待办管理、IT资产管理、知识库、本地OCR、虚拟MFA、AI助手以及开发运维工具于一体。

### 5.5 README内容结构

英文及中文README均包含：

1. 项目名称及Logo。
2. 项目简介。
3. 当前版本。
4. 功能特性。
5. 应用截图。
6. 支持的平台。
7. 技术架构。
8. 技术栈。
9. 项目目录结构。
10. 安装及使用说明。
11. 本地开发说明。
12. Android构建说明。
13. iOS构建说明。
14. AI服务配置说明。
15. 数据安全及隐私说明。
16. 国际化支持。
17. 旧包名数据迁移说明。
18. 已知限制。
19. 开发规范。
20. 贡献指南。
21. License。

根据实际项目规模合理组织内容。

不得为了README完整而编造应用截图、下载地址、许可证、测试状态或平台支持情况。

如果仓库尚未包含LICENSE文件，不得擅自声明MIT、Apache-2.0或其他许可证。

### 5.6 功能介绍

根据项目真实实现介绍：

Task Management：

- Task reminders.
- Recurring tasks.
- Task categories.
- Snooze reminders.
- Create next tasks.

IT Asset Management：

- Asset inventory.
- Expiration tracking.
- Offline OCR.
- AI-assisted asset import.

Knowledge Base：

- Hierarchical categories.
- Markdown documents.
- Tags and favorites.
- Document history.
- Attachments.

Security Tools：

- TOTP authenticator.
- QR code import.
- Password generator.
- Hash calculator.

Developer and Network Tools：

- JSON formatter.
- Base64 converter.
- DNS lookup.
- SSL/TLS certificate checker.
- HTTP checker.
- TCP connectivity checker.
- Other existing utilities.

AI Assistant：

- OpenAI-compatible API.
- Configurable endpoint and model.
- AI-assisted task management.
- Knowledge retrieval.
- Asset analysis.

上述功能必须根据真实源码确认，未实现内容不能写入已支持列表。

### 5.7 隐私及安全说明

README必须准确说明：

- 核心业务数据主要保存在本地。
- 本地OCR无需将图片上传至云端。
- TOTP验证码支持离线生成。
- MFA密钥使用项目实际安全存储机制。
- AI服务根据用户配置调用外部API。
- 使用AI时，必要的授权文本数据可能发送至用户配置的AI服务。
- 网络检测工具会访问用户指定的网络目标。
- 普通业务备份与MFA备份的区别。

不得将整个应用描述为完全没有网络请求。

不得宣称经过第三方安全认证，除非确实存在认证证据。

### 5.8 README徽章

可以根据实际项目增加：

- Flutter。
- Dart。
- Version。
- Platform。
- License。
- Build Status。

徽章必须使用真实信息。

禁止添加不存在的CI状态、虚假下载数量或未经确认的开源许可证。

### 5.9 README截图及文档资源

建议统一文档资源目录：

```text
docs/
└── images/
    ├── logo.png
    ├── screenshots/
    │   ├── en/
    │   └── zh_CN/
    └── architecture/
```

如果暂时没有真实英文版截图，可以先保留已有截图并注明语言。

禁止使用虚假界面截图冒充实际应用。

不得将包含真实MFA验证码、云平台账号、服务器IP及其他隐私内容的截图提交至仓库。

### 5.10 中英文文档同步

两份README必须保持以下信息一致：

- 版本号。
- 应用包名。
- 功能列表。
- 平台支持。
- 构建命令。
- 数据迁移说明。
- 隐私说明。
- 许可证。
- 已知限制。

在AGENTS.md中增加规则：

任何涉及项目简介、功能支持、安装方式及版本信息的README修改，必须同步更新README.md与README_CN.md。

---

## 六、应用国际化总体技术方案

### 6.1 技术选型

优先使用Flutter官方国际化机制：

- flutter_localizations。
- intl。
- ARB语言资源文件。
- Flutter gen_l10n。
- AppLocalizations。

复用现有Riverpod状态管理机制。

禁止为国际化引入另一套状态管理框架。

禁止通过大量if判断当前语言直接返回不同字符串。

禁止在每个页面单独维护中英文Map。

禁止使用远程翻译API实现基础界面国际化。

应用所有基础界面语言资源必须内置，支持完全离线切换。

### 6.2 第一阶段支持语言

| Locale | 语言 | 状态 |
|---|---|---|
| en | English | 必须支持 |
| zh_Hans | 简体中文 | 必须支持 |

本次暂不增加：

- 繁体中文。
- 日语。
- 韩语。
- 法语。
- 德语。
- 西班牙语。
- 其他语言。

架构必须支持未来通过增加ARB资源文件扩展其他语言。

### 6.3 系统语言适配规则

默认跟随系统语言。

明确支持：

- en。
- en_US。
- en_GB。
- zh_CN。
- zh_Hans。
- zh_Hans_CN。
- zh_SG等适用简体中文的地区语言。

当系统语言列表中存在应用支持的语言时，按照系统语言优先顺序匹配。

如果没有匹配语言，默认使用英文。

对于暂未支持的繁体中文：

- 不得声称已经支持繁体中文。
- 本次可以明确回退至简体中文。
- 在文档中说明回退策略。

语言解析逻辑应正确识别languageCode、scriptCode及countryCode。

不能仅通过判断系统语言是否等于zh_CN来确定中文。

### 6.4 Flutter依赖配置

检查当前Flutter SDK及pubspec.lock。

在pubspec.yaml中增加或复用：

```yaml
dependencies:
  flutter:
    sdk: flutter

  flutter_localizations:
    sdk: flutter

  intl: any

flutter:
  generate: true
```

intl版本应根据当前Flutter SDK实际约束进行解析。

如果项目已经固定兼容版本，不需要无条件替换为any。

不得重复声明现有intl依赖。

不因国际化无条件升级全部其他依赖。

### 6.5 国际化目录结构

建议：

```text
lib/
├── l10n/
│   ├── app_en.arb
│   ├── app_zh_Hans.arb
│   └── generated/
│
├── app/
│   └── providers/
│       └── locale_provider.dart
│
└── core/
    └── localization/
        ├── locale_resolver.dart
        ├── localized_error_mapper.dart
        └── localized_category_resolver.dart
```

根据项目实际架构调整。

不要为国际化创建重复的全局配置服务。

### 6.6 l10n.yaml

在项目根目录建立或完善：

```yaml
arb-dir: lib/l10n
template-arb-file: app_en.arb
output-localization-file: app_localizations.dart
output-class: AppLocalizations
output-dir: lib/l10n/generated
untranslated-messages-file: untranslated_messages.json
```

根据实际Flutter SDK支持的配置项进行调整。

以英文ARB作为模板文件。

生成代码通过当前Flutter版本支持的gen_l10n机制产生。

禁止手动修改自动生成的本地化Dart文件。

执行：

```bash
flutter gen-l10n
```

确保语言资源能够正常生成。

---

## 七、应用语言配置及状态管理

### 7.1 语言设置

在现有设置页面增加语言设置项。

中文：

语言

英文：

Language

支持：

| 设置选项 | 保存值 |
|---|---|
| 跟随系统 / System default | system |
| 简体中文 | zh_Hans |
| English | en |

默认值：

```text
system
```

### 7.2 配置存储

优先复用现有SharedPreferences或统一应用配置服务。

新增配置：

| 配置Key | 类型 | 默认值 | 说明 |
|---|---|---|---|
| app.locale | String | system | 应用语言偏好 |

不需要为语言设置新增SQLite业务表。

不需要新增复杂的语言配置数据库。

如果项目已有等价语言配置，直接复用。

### 7.3 Locale Provider

通过现有Riverpod架构管理语言状态。

建议职责：

- 读取用户语言设置。
- 更新语言设置。
- 持久化语言设置。
- 解析系统语言。
- 提供当前有效Locale。
- 响应语言变化。

跟随系统时，MaterialApp的locale应按照Flutter支持方式使用系统语言解析。

手动选择语言时，使用明确的Locale覆盖系统语言。

### 7.4 MaterialApp配置

根据当前项目实际MaterialApp或MaterialApp.router结构，接入：

- AppLocalizations.localizationsDelegates。
- AppLocalizations.supportedLocales。
- locale。
- localeListResolutionCallback或适用语言解析机制。
- onGenerateTitle。

参考：

```dart
MaterialApp.router(
  locale: selectedLocale,
  localizationsDelegates:
      AppLocalizations.localizationsDelegates,
  supportedLocales:
      AppLocalizations.supportedLocales,
  onGenerateTitle: (context) {
    return AppLocalizations.of(context)!.appName;
  },
  routerConfig: router,
);
```

以上为集成方式示例。

实际代码应根据当前Flutter版本、生成代码可空性及项目结构调整。

### 7.5 动态切换要求

用户在设置中修改语言后：

- 当前应用界面立即更新。
- 无需手动重启应用。
- 不重复初始化数据库。
- 不清空已有页面状态。
- 不重复创建Provider实例。
- 不清空当前AI聊天。
- 不重新生成周期任务。
- 不重复注册全部通知。
- 不破坏MFA锁定状态。

跟随系统模式下，系统语言变化后应用应正确响应。

应用重启后保留用户之前选择的语言。

---

## 八、ARB语言资源设计

### 8.1 命名规范

本地化Key使用稳定的英文lowerCamelCase命名。

例如：

```text
appName
commonSave
commonCancel
commonConfirm
commonDelete
commonEdit
commonSearch
commonRetry
commonLoading
commonMore
navigationTasks
navigationWorkspace
navigationKnowledge
taskCreateTitle
taskCompleted
taskOverdue
assetDetailTitle
mfaPageTitle
knowledgeCategoryTitle
settingsLanguage
errorNetworkTimeout
```

禁止直接使用中文原文作为翻译Key。

禁止使用无实际含义的：

```text
text1
text2
titleNew
message123
```

### 8.2 英文资源示例

app_en.arb：

```json
{
  "@@locale": "en",
  "appName": "ToolBox",
  "commonSave": "Save",
  "commonCancel": "Cancel",
  "commonConfirm": "Confirm",
  "commonDelete": "Delete",
  "commonEdit": "Edit",
  "commonSearch": "Search",
  "commonRetry": "Retry",
  "navigationTasks": "Tasks",
  "navigationWorkspace": "Workspace",
  "navigationKnowledge": "Knowledge",
  "settingsLanguage": "Language",
  "settingsSystemDefault": "System default",
  "workspaceMoreTools": "More tools",
  "workspaceMyTools": "My tools",
  "knowledgeMoreCategories": "More categories",
  "knowledgeFavoriteCategories": "Favorite categories"
}
```

### 8.3 简体中文资源示例

app_zh_Hans.arb：

```json
{
  "@@locale": "zh_Hans",
  "appName": "工具匣",
  "commonSave": "保存",
  "commonCancel": "取消",
  "commonConfirm": "确认",
  "commonDelete": "删除",
  "commonEdit": "编辑",
  "commonSearch": "搜索",
  "commonRetry": "重试",
  "navigationTasks": "待办",
  "navigationWorkspace": "工作",
  "navigationKnowledge": "知识库",
  "settingsLanguage": "语言",
  "settingsSystemDefault": "跟随系统",
  "workspaceMoreTools": "更多工具",
  "workspaceMyTools": "我的工具",
  "knowledgeMoreCategories": "更多分类",
  "knowledgeFavoriteCategories": "常用分类"
}
```

以上仅为资源格式示例。

必须扫描整个项目并补充所有真实需要国际化的文本。

### 8.4 动态参数

禁止使用简单字符串拼接实现复杂业务提示。

例如不要使用：

```dart
'共' + count.toString() + '个任务'
```

应使用ARB占位符：

```json
{
  "taskCount": "{count, plural, =0{No tasks} =1{1 task} other{{count} tasks}}",
  "@taskCount": {
    "placeholders": {
      "count": {
        "type": "int"
      }
    }
  }
}
```

中文对应资源：

```json
{
  "taskCount": "共 {count} 个任务"
}
```

正确处理：

- 数量。
- 单数及复数。
- 用户名称。
- 资产名称。
- 日期。
- 时间。
- 剩余天数。
- 错误信息。

### 8.5 公共资源复用

语义一致的文本应复用公共翻译Key。

例如：

- Save。
- Cancel。
- Delete。
- Confirm。
- Copy。
- Retry。

但对于不同业务语义，不应仅因中文文字相同就强行共用一个Key。

翻译应保留上下文及实际业务含义。

---

## 九、全应用国际化覆盖范围

本次必须覆盖整个应用，不允许只翻译首页及底部导航。

### 9.1 全局界面

包括：

- 应用名称。
- 底部导航。
- 页面标题。
- 按钮。
- 菜单。
- 对话框。
- SnackBar。
- Toast。
- 加载状态。
- 空数据状态。
- 错误状态。
- 权限提示。
- 删除确认。
- 保存成功提示。
- 复制成功提示。
- 搜索输入提示。
- 分页提示。
- 无网络提示。
- 无搜索结果提示。

### 9.2 待办模块

包括：

- 待办首页。
- 全部任务。
- 历史任务。
- 新增任务。
- 编辑任务。
- 任务详情。
- 任务分类。
- 任务优先级。
- 任务状态。
- 周期规则。
- 日期分组。
- 已逾期。
- 今天。
- 明天。
- 未来任务。
- 标记完成。
- 稍后提醒。
- 生成下次待办。
- 完成并生成下次待办。
- 删除任务。
- 关联资产。

### 9.3 资产模块

包括：

- 资产首页。
- 资产列表。
- 资产分类。
- 资产详情。
- 新增资产。
- 编辑资产。
- 资产状态。
- 资产类型。
- 云服务商。
- 计费方式。
- 到期时间。
- 剩余有效期。
- 资产关联任务。
- SSL证书检测结果。
- 导入及更新提示。

### 9.4 OCR及资产导入

包括：

- 拍照。
- 从相册选择。
- 图片裁剪。
- 本地文字识别。
- 正在识别。
- 正在分析。
- OCR结果预览。
- 资产识别结果。
- 批次处理进度。
- 部分成功。
- 失败重试。
- 取消识别。
- 重复资产。
- 导入确认。
- 导入结果。

OCR原始识别文字不得自动翻译。

资产名称、实例ID、IP地址及其他实际业务数据不得因为语言切换而发生变化。

### 9.5 MFA模块

包括：

- 身份验证器。
- 账号管理。
- 新增账号。
- 扫描二维码。
- 手动输入密钥。
- 密钥校验失败。
- 身份验证。
- 解锁提示。
- 空闲锁定。
- 剩余有效时间。
- 复制验证码。
- 删除账号。
- 密钥替换。
- 加密备份。
- 备份恢复。
- 安全警告。

不得翻译或修改：

- MFA Secret Key。
- 动态验证码。
- 用户账号名称。
- Issuer原始值。
- 标准otpauth URI。
- 算法标识SHA1、SHA256、SHA512。

### 9.6 知识库

包括：

- 知识库首页。
- 全部知识。
- 常用分类。
- 更多分类。
- 我的收藏。
- 最近阅读。
- 最近编辑。
- 草稿。
- 分类管理。
- 标签管理。
- 文档编辑。
- Markdown预览。
- 历史版本。
- 文档恢复。
- 附件管理。
- 文档搜索。
- AI读取权限。

用户创建的文档标题、正文、标签及分类名称不得随语言变化自动翻译。

### 9.7 工作页面及工具箱

包括：

- 工作页面。
- 我的工具。
- 更多工具。
- 添加工具。
- 移除工具。
- 调整排序。
- 恢复默认布局。
- 工具分类。
- 运维管理。
- 安全工具。
- 网络工具。
- 开发工具。

所有已注册工具的：

- 名称。
- 描述。
- 页面标题。
- 输入提示。
- 操作按钮。
- 输出字段名称。
- 错误提示。

均需要支持国际化。

### 9.8 设置及备份

包括：

- 应用设置。
- AI设置。
- 语言设置。
- 主题设置。
- 通知设置。
- 精确闹钟授权。
- 提醒健康检查。
- 存储管理。
- 数据备份。
- 数据恢复。
- 备份密码。
- 恢复确认。
- 版本信息。
- 关于应用。
- 隐私说明。

---

## 十、系统内置分类及数据库国际化

这是本次国际化开发的重点。

### 10.1 区分显示文本及业务数据

数据库中的数据分为：

1. 系统内置分类。
2. 用户自定义分类。
3. 业务枚举。
4. 用户输入内容。
5. 稳定业务标识。

只有系统内置显示文本及枚举显示名称需要国际化。

业务标识及用户输入数据保持原值。

### 10.2 系统内置任务分类

例如：

| 稳定业务标识 | 中文 | 英文 |
|---|---|---|
| ssl_renewal | SSL证书更换 | SSL Certificate Renewal |
| server_renewal | 服务器续费 | Server Renewal |
| domain_renewal | 域名续费 | Domain Renewal |
| database_inspection | 数据库巡检 | Database Inspection |
| backup_check | 数据备份检查 | Backup Verification |
| security_scan | 安全漏洞扫描 | Security Scan |
| other | 其他 | Other |

以上业务标识仅为设计示例。

必须优先使用当前数据库中已经存在的稳定分类ID。

不得擅自修改现有分类主键。

### 10.3 内置知识分类

例如：

| 中文 | 英文 |
|---|---|
| Linux运维 | Linux Administration |
| 数据库 | Databases |
| Web服务 | Web Services |
| 云计算 | Cloud Computing |
| 网络技术 | Networking |
| 安全运维 | Security Operations |
| 监控告警 | Monitoring and Alerts |
| 故障案例 | Incident Cases |
| 运维规范 | Operations Standards |
| 其他 | Other |

根据现有真实分类进行翻译。

内置MFA分类、资产分类及工具分类采用相同原则。

### 10.4 分类本地化实现

优先通过稳定ID映射本地化资源。

例如：

```text
categoryId
    ↓
LocalizedCategoryResolver
    ↓
AppLocalizations
    ↓
当前语言显示名称
```

语言切换时只改变显示结果。

不执行数据库分类名称批量UPDATE。

不重新初始化分类。

不复制英文分类生成另一套数据。

不创建中文及英文两套相同分类记录。

### 10.5 用户自定义分类

用户创建的分类必须保持原名称。

例如用户创建：

```text
生产环境MySQL
```

切换至英文后仍显示：

```text
生产环境MySQL
```

禁止自动翻译用户内容。

对于用户修改过名称的系统内置分类，应优先保留用户自定义名称。

不得因为国际化而覆盖用户个性化设置。

### 10.6 历史分类兼容

检查现有数据库是否包含：

- is_system。
- category_id。
- system_key。
- normalized_name。
- 其他稳定分类标识。

如果已有稳定内置分类ID，直接复用。

如果没有可靠标识，不允许仅根据中文分类名称进行不安全的批量覆盖。

需要根据历史初始化代码及实际数据结构设计兼容方案。

只有确实无法通过现有字段解决时，才考虑新增必要字段。

可能需要的兼容字段示例：

| 字段 | 类型 | 默认值 | 用途 |
|---|---|---|---|
| localization_key | TEXT | NULL | 系统内置分类本地化标识 |

该字段不是本次必须新增字段。

如果能够通过现有稳定ID完成映射，则不增加数据库字段。

如确实新增字段，必须：

- 增加正式迁移。
- 保留全部原有分类。
- 仅为能够可靠识别的内置分类建立映射。
- 验证备份恢复。
- 验证用户自定义分类不受影响。

### 10.7 业务枚举国际化

数据库仍然保存：

```text
pending
completed
cancelled
snoozed
normal
high
urgent
unknown
healthy
warning
critical
```

UI根据当前语言将其显示为：

| 业务值 | 中文 | 英文 |
|---|---|---|
| pending | 待处理 | Pending |
| completed | 已完成 | Completed |
| cancelled | 已取消 | Cancelled |
| snoozed | 已延迟 | Snoozed |
| normal | 普通 | Normal |
| high | 高 | High |
| urgent | 紧急 | Urgent |

禁止将数据库状态值直接修改为中文或其他语言。

API参数、AI Tool Schema、JSON字段及数据库查询条件继续使用稳定业务值。

---

## 十一、FeatureRegistry国际化

检查现有FeatureRegistry或ToolRegistry。

当前工具注册机制可能直接使用中文name及description。

本次需要支持根据当前语言动态获取工具名称。

建议保留：

- moduleId。
- groupId。
- route。
- iconKey。
- sortOrder。
- requiresNetwork。
- requiresAuthentication。
- isSensitive。

显示名称及描述通过本地化映射获得。

可以通过：

- 稳定moduleId映射。
- 本地化Key。
- 接收AppLocalizations的显示函数。

选择符合当前架构的最小实现方式。

禁止将BuildContext持久化至全局业务注册对象。

禁止修改已有moduleId。

例如：

```text
json_formatter
```

继续作为稳定ID。

显示名称：

```text
中文：JSON格式化
英文：JSON Formatter
```

用户原有tool_favorites记录继续有效。

切换语言后：

- 我的工具自动更新名称。
- 更多工具自动更新名称。
- 工具分类自动更新名称。
- 搜索支持当前语言的显示名称。
- 工具路由及收藏状态不发生变化。

可保留必要英文关键词及技术别名，方便用户搜索。

---

## 十二、日期、时间、数字及格式国际化

### 12.1 日期显示

使用intl及Flutter提供的本地化日期能力。

不要在所有页面硬编码：

```text
yyyy年MM月dd日
```

根据当前语言显示合理格式。

例如：

中文：

```text
2026年12月8日
星期二
```

英文：

```text
Dec 8, 2026
Tuesday
```

具体格式采用统一规则及用户系统偏好。

### 12.2 时间显示

尊重系统12小时或24小时时间设置。

不要仅根据语言决定12小时或24小时。

时间格式变化只影响显示。

不得改变：

- 数据库存储时间。
- UTC时间戳。
- 时区。
- 任务计划时间。
- TOTP时间计算。
- SSL证书有效期。

### 12.3 数量及数字

统一处理：

- 千位分隔符。
- 小数。
- 百分比。
- 文件大小。
- 剩余天数。
- 资产数量。
- 任务数量。

使用合适的Locale格式化能力。

### 12.4 金额及货币

如果项目存在资产价格及续费金额：

- 使用实际currency_code。
- 不根据应用语言自动改变货币种类。
- 不进行自动汇率转换。
- 不改变数据库中的原始金额。

例如CNY金额切换至英文后仍然是CNY。

### 12.5 技术字段

以下内容保持技术原始格式：

- IP地址。
- UUID。
- JSON。
- Base64。
- JWT。
- URL。
- Cron表达式。
- Shell命令。
- SQL语句。
- 代码片段。
- HTTP状态码。
- 云平台实例ID。

仅翻译字段标签、说明及错误提示。

---

## 十三、本地通知国际化

### 13.1 通知文本

本地通知涉及App关闭或后台运行场景。

不能只依赖Widget中的AppLocalizations。

需要通过现有通知服务获取当前有效语言。

覆盖：

- 通知标题。
- 通知正文中的系统文本。
- 通知操作按钮。
- 测试提醒。
- 稍后提醒。
- 标记完成。
- 延迟10分钟。
- 延迟1小时。
- 延迟1周。
- 延迟1个月。
- 延迟3个月。
- 通知权限提示。
- 提醒健康检查。

用户创建的任务名称及描述保持原值。

### 13.2 通知语言策略

新注册的通知使用当前有效语言。

对于已经注册的未来通知，需要根据平台通知实现判断是否支持更新文本。

如果语言切换后需要重新调度：

- 仅更新需要更新的未来通知。
- 保持原有任务ID。
- 保持原有通知ID映射。
- 保持原提醒时间。
- 保持任务状态。
- 不重复生成周期任务。
- 不重新创建业务任务。
- 保证更新过程幂等。
- 注册失败时进入原有通知修复流程。

禁止为了切换语言直接取消全部通知后不进行可靠恢复。

### 13.3 Android通知渠道

保持现有渠道ID不变。

渠道显示名称及描述根据实际Android API支持能力进行本地化。

不得创建中英文两套重复通知渠道。

不得因修改渠道显示名称导致用户原有通知权限、声音或重要性偏好丢失。

### 13.4 后台通知回调

后台回调、冷启动及通知操作需要能够安全读取语言配置。

不允许依赖已经销毁的BuildContext。

不允许为了读取语言配置重复初始化多个数据库实例。

如果语言初始化失败，使用明确的英文默认资源作为降级方案。

### 13.5 通知测试

测试：

- 中文通知。
- 英文通知。
- 中文系统下创建任务后切换英文。
- 英文系统下创建任务后切换中文。
- App被系统回收后的通知。
- 通知点击跳转。
- 通知操作按钮。
- 通知恢复。
- 备份恢复后的通知语言。

保持原有通知可靠性及提醒时间不受影响。

---

## 十四、AI助手国际化

### 14.1 AI界面

完整翻译：

- AI助手标题。
- 新建会话。
- 历史会话。
- 发送。
- 停止生成。
- 重新生成。
- 清空会话。
- 模型设置。
- 请求失败。
- 网络异常。
- Token限制。
- 工具调用状态。
- 业务操作确认卡片。
- 操作成功及失败结果。

### 14.2 AI回复语言

在现有Prompt构建流程中增加必要的语言偏好。

默认策略：

- 用户明确要求某种语言时，优先遵从用户要求。
- 用户没有明确要求时，优先根据用户实际输入语言回答。
- 无法判断时，使用当前应用显示语言。

不要因为用户将App设置为英文，就强制禁止AI使用中文回答。

### 14.3 AI内部协议保持稳定

以下内容不随应用语言切换：

- Tool Calling名称。
- JSON Schema字段名。
- action类型。
- operationId。
- 数据库字段。
- 资产类型标识。
- 任务状态标识。
- 业务枚举。

例如：

```text
prepare_create_task
prepare_update_task
get_asset_details
search_knowledge
```

继续使用稳定英文工具名称。

不得为中文及英文分别创建两套AI工具。

### 14.4 AI业务确认卡片

AI返回结构化业务数据后，由Flutter界面根据当前Locale展示。

例如：

模型返回：

```json
{
  "operation": "create_task",
  "priority": "high"
}
```

中文界面显示：

```text
创建任务
优先级：高
```

英文界面显示：

```text
Create Task
Priority: High
```

AI无需为不同语言返回不同业务字段结构。

### 14.5 AI及OCR安全约束

本次国际化不得削弱：

- AI敏感数据出站检查。
- MFA数据隔离。
- 知识库读取授权。
- AI写入确认机制。
- 操作计划版本校验。
- 幂等性。
- OCR分批处理。
- Token预算控制。

禁止将用户内容发送至远程翻译API实现界面翻译。

用户历史聊天及知识文档不因语言切换自动翻译。

---

## 十五、Android原生资源国际化

### 15.1 应用桌面名称

创建或完善：

```text
android/app/src/main/res/values/strings.xml
android/app/src/main/res/values-zh-rCN/strings.xml
```

根据实际Android版本及现有资源策略，可补充适当的简体中文语言资源限定符。

默认英文：

```xml
<resources>
    <string name="app_name">ToolBox</string>
</resources>
```

简体中文：

```xml
<resources>
    <string name="app_name">工具匣</string>
</resources>
```

AndroidManifest使用：

```xml
android:label="@string/app_name"
```

不得继续硬编码：

```xml
android:label="工具匣"
```

### 15.2 原生提示文字

检查应用自定义原生代码中的：

- 权限提示。
- 身份验证提示。
- 截图保护提示。
- 错误提示。
- 通知渠道描述。
- 文件共享提示。

将实际需要国际化的原生文本迁移至Android资源。

系统自身生成的权限对话框由系统及平台负责本地化。

不要重复实现系统权限弹窗。

### 15.3 Android应用语言设置

根据目标Android版本及现有Flutter集成方式，评估Android系统级单应用语言设置支持。

如实现Android 13及以上单应用语言配置，应正确处理localeConfig及应用内语言设置之间的关系。

不得同时维护两套互相冲突的语言事实来源。

本次优先保证Flutter应用内语言切换及跟随系统正常。

原生桌面名称可以根据系统或平台应用语言配置显示。

不得承诺Flutter内部手动切换语言后，所有Android Launcher桌面名称都会立即更新。

---

## 十六、iOS原生资源国际化

如果项目支持iOS，创建或完善：

```text
ios/Runner/en.lproj/InfoPlist.strings
ios/Runner/zh-Hans.lproj/InfoPlist.strings
```

英文：

```text
"CFBundleDisplayName" = "ToolBox";
```

中文：

```text
"CFBundleDisplayName" = "工具匣";
```

同时根据实际权限配置翻译：

- NSCameraUsageDescription。
- NSPhotoLibraryUsageDescription。
- NSFaceIDUsageDescription。
- 其他实际存在的权限用途描述。

不得新增应用没有使用的权限。

检查：

- CFBundleLocalizations。
- Xcode项目本地化配置。
- InfoPlist.strings资源是否实际打包。
- 应用桌面显示名称。
- 系统单应用语言设置。

如果当前环境无法执行iOS构建，明确记录未验证事项。

---

## 十七、界面布局兼容

英文文本通常比中文文本更长。

本次必须专项检查：

- 底部导航标签。
- AppBar标题。
- 工具宫格。
- 知识分类卡片。
- 任务状态标签。
- MFA账号操作按钮。
- 资产字段名称。
- 对话框按钮。
- 设置列表。
- AI确认操作卡片。
- 通知健康检查。
- 备份恢复页面。

重点避免：

- RenderFlex overflow。
- 英文文字被严重截断。
- 按钮宽度不足。
- 多语言切换后布局错乱。
- 固定中文文本宽度。
- 统计卡片文字溢出。
- 小屏幕无法完成操作。

根据实际情况使用：

- Flexible。
- Expanded。
- Wrap。
- 合理换行。
- 自适应尺寸。
- 必要的Tooltip。
- 合理文字省略。

不得通过统一缩小字体解决所有英文布局问题。

保持现有V3.3.0界面结构：

1. Tasks / 待办。
2. Workspace / 工作。
3. Knowledge / 知识库。

不修改底部Tab顺序。

不重新设计整个UI。

---

## 十八、错误信息及业务提示国际化

检查现有AppException及ErrorHandler。

业务层优先返回稳定错误类型及必要参数。

UI层根据当前语言显示用户可理解的错误。

例如：

| 错误标识 | 中文 | 英文 |
|---|---|---|
| network_timeout | 网络请求超时 | Network request timed out |
| permission_denied | 权限未授权 | Permission denied |
| data_not_found | 记录不存在 | Record not found |
| invalid_input | 输入内容无效 | Invalid input |
| backup_failed | 备份失败 | Backup failed |
| restore_failed | 恢复失败 | Restore failed |
| authentication_failed | 身份验证失败 | Authentication failed |

保留底层异常及必要脱敏诊断信息。

禁止直接翻译或修改底层异常堆栈。

禁止为了国际化在DAO、Repository及所有业务Service中引入BuildContext。

通过统一错误映射机制减少重复翻译判断。

---

## 十九、全项目硬编码文本排查

扫描lib目录及原生源码。

检查所有用户可见的：

- Text。
- TextSpan。
- AppBar title。
- InputDecoration labelText。
- hintText。
- helperText。
- tooltip。
- SnackBar。
- AlertDialog。
- PopupMenuItem。
- DropdownMenuItem。
- 按钮文字。
- 表格标题。
- 图表标签。
- Semantics label。
- 无障碍提示。
- 异常提示。
- 通知文本。
- 内置分类名称。
- 工具名称及描述。

所有应该国际化的用户可见文本迁移至ARB资源。

允许继续保留的硬编码内容：

- 技术协议名称。
- 业务枚举。
- JSON字段。
- 数据库表名。
- SQL语句。
- 代码示例。
- 命令示例。
- 正则表达式。
- 云平台标准名称。
- 测试数据。
- 用户原始输入。
- 内部调试信息。

禁止机械地将所有中文字符串都视为UI文本。

尤其不得修改数据库历史初始化语义及安全协议。

---

## 二十、数据库及配置变更控制

本次原则上：

- 新增业务数据库表：0。
- 删除业务数据库表：0。
- 修改业务主键：0。
- 新增独立业务功能：0。

预计新增配置：

| 配置Key | 类型 | 默认值 |
|---|---|---|
| app.locale | String | system |

系统内置分类国际化优先复用现有稳定分类ID。

仅当当前数据库无法表达必要的系统分类本地化关系时，才新增必要字段。

如果没有实际数据库结构变化，不增加SQLite schema version。

不得因为应用版本升级至3.4.0而无意义修改数据库版本。

包名变化导致新应用具有独立数据目录，但不代表需要重新设计数据库结构。

---

## 二十一、自动化测试要求

### 21.1 包名测试

验证：

- Android最终applicationId正确。
- Android namespace正确。
- MainActivity正常加载。
- 所有原生组件能够正常注册。
- MethodChannel通信正常。
- 文件分享正常。
- OCR正常。
- MFA正常。
- 通知权限正常。
- 精确闹钟申请正常。
- Debug构建正常。
- Release构建正常。

如存在构建变体，检查实际applicationId及配置。

### 21.2 国际化资源测试

验证：

- 英文ARB合法。
- 中文ARB合法。
- 翻译Key完整。
- 动态参数一致。
- 参数类型一致。
- ICU复数格式正确。
- gen_l10n正常执行。
- 不存在缺失必要翻译资源的问题。

不得通过删除英文模板Key掩盖中文翻译缺失。

### 21.3 语言解析测试

至少测试：

| 输入语言 | 预期显示 |
|---|---|
| en_US | English |
| en_GB | English |
| zh_CN | 简体中文 |
| zh_Hans_CN | 简体中文 |
| zh_SG | 简体中文 |
| zh_TW | 简体中文回退 |
| ja_JP | English |
| ko_KR | English |
| fr_FR | English |
| 不支持语言且系统第二语言为英文 | English |

按照最终确定的多语言优先匹配逻辑增加必要测试。

### 21.4 语言持久化测试

验证：

- 首次安装默认跟随系统。
- 用户手动选择英文。
- 用户手动选择简体中文。
- 切回跟随系统。
- 应用重启后偏好保持。
- 系统语言变化后正确适配。
- 手动语言不受系统语言变化错误覆盖。
- 语言切换不会重置其他用户配置。

### 21.5 Widget测试

使用不同Locale构建：

- 待办首页。
- 工作页面。
- 知识库首页。
- 设置页面。
- 更多工具。
- 更多分类。
- 任务详情。
- 资产详情。
- MFA页面。
- AI助手。

验证显示正确语言。

同时检查长文本及小屏幕布局。

### 21.6 数据完整性测试

验证语言切换前后：

- 任务ID不变。
- 任务状态不变。
- 提醒时间不变。
- 资产ID不变。
- 资产名称不变。
- MFA账号参数不变。
- 知识文档内容不变。
- 用户自定义分类不变。
- 工具收藏不变。
- 知识分类收藏不变。
- 数据库记录数量不变。

系统内置分类只改变显示文本，不改变业务关系。

### 21.7 旧包名备份恢复测试

使用合成测试数据：

1. 从旧包名版本生成普通业务备份。
2. 从旧包名版本生成MFA独立加密备份。
3. 安装新包名版本。
4. 导入普通业务备份。
5. 导入MFA备份。
6. 对比任务、资产、知识文档及附件。
7. 对比测试MFA验证码。
8. 验证通知重新调度。
9. 验证语言设置。
10. 验证旧应用数据未被修改。

未具备旧APK或实际设备时，使用兼容性测试验证能够覆盖的部分，并明确记录限制。

不能将模拟测试冒充真实跨包名迁移测试。

### 21.8 原有功能回归

执行当前已有自动化测试及质量检查。

重点保证：

- 数据库安全。
- MFA安全。
- 备份恢复。
- AI敏感数据过滤。
- AI操作确认。
- OCR分批隔离。
- 本地通知。
- 任务周期计算。
- 用户配置。

不允许为了国际化而删除原有业务测试。

---

## 二十二、开发实施顺序

### 第一阶段：项目检查及迁移准备

- 检查当前代码基线。
- 检查当前包名。
- 检查原生配置。
- 检查备份恢复能力。
- 检查所有内置分类稳定标识。
- 检查已有国际化能力。
- 建立修改清单。

### 第二阶段：应用包名修改

- 修改Android applicationId。
- 修改namespace。
- 迁移Kotlin或Java源码包路径。
- 修改必要原生引用。
- 检查Manifest。
- 检查MethodChannel。
- 检查通知及权限。
- 检查iOS Bundle Identifier。
- 执行构建及基础回归。

### 第三阶段：Flutter国际化基础设施

- 配置flutter_localizations。
- 配置intl。
- 配置l10n.yaml。
- 创建ARB语言资源。
- 接入AppLocalizations。
- 接入Locale Provider。
- 实现系统语言解析。
- 实现语言设置及持久化。

### 第四阶段：全应用文本国际化

按模块逐步完成：

- 全局公共组件。
- 待办。
- 工作页面。
- 工具箱。
- IT资产。
- OCR。
- MFA。
- 知识库。
- AI助手。
- 设置。
- 备份恢复。

每完成一个模块执行必要测试。

### 第五阶段：业务数据及原生国际化

- 系统内置分类映射。
- FeatureRegistry国际化。
- 日期时间格式。
- 错误信息映射。
- 本地通知。
- Android应用显示名称。
- iOS应用显示名称。
- 原生权限说明。
- AI回复语言偏好。

### 第六阶段：README双语言建设

- 创建英文README。
- 创建简体中文README。
- 增加语言切换链接。
- 更新实际功能说明。
- 更新构建说明。
- 更新应用包名。
- 更新数据迁移说明。
- 更新隐私说明。

### 第七阶段：测试及交付

- 国际化资源完整性测试。
- 语言切换测试。
- 全页面布局检查。
- 包名变更测试。
- 原有功能回归。
- 备份兼容性验证。
- Android Release构建。
- iOS构建验证，环境支持时。
- 更新版本及项目文档。

每个阶段完成后执行对应测试。

禁止所有阶段全部修改完毕后才第一次编译项目。

---

## 二十三、版本号及构建

修改pubspec.yaml：

```yaml
version: 3.4.0+新的构建号
```

构建号根据当前实际版本递增。

完成后执行：

```bash
flutter pub get

flutter gen-l10n

dart format --output=none --set-exit-if-changed lib test

flutter analyze

flutter test

flutter build apk --release --split-per-abi

flutter build appbundle --release
```

如果现有构建环境支持iOS，则执行必要的iOS构建验证。

如需清理旧包名导致的构建缓存，可以安全清理生成的构建产物。

不得清理真实设备中的应用数据。

不得删除用户数据库。

正式APK产物必须确认包名为：

```text
io.github.zgx.toolbox
```

使用实际可用的Android SDK工具检查最终Manifest及APK标识。

不能只根据Gradle配置推测最终APK包名。

---

## 二十四、项目文档更新

更新实际存在的：

```text
README.md
README_CN.md
CHANGELOG.md
AGENTS.md
ARCHITECTURE.md
SECURITY.md
DATABASE.md
```

新增或完善：

```text
docs/INTERNATIONALIZATION.md
docs/PACKAGE_MIGRATION.md
```

### 24.1 INTERNATIONALIZATION.md

必须说明：

- 国际化技术方案。
- 支持语言。
- 默认语言。
- 系统语言解析规则。
- 未支持语言回退策略。
- ARB资源目录。
- 如何新增翻译Key。
- 如何生成本地化代码。
- 如何新增语言。
- 系统分类国际化策略。
- FeatureRegistry国际化策略。
- 通知国际化。
- AI语言策略。
- 原生应用名称国际化。
- 测试要求。

### 24.2 PACKAGE_MIGRATION.md

必须说明：

- 旧包名。
- 新包名。
- 修改原因。
- Android标识变化。
- iOS标识变化。
- 新旧应用安装关系。
- 数据迁移风险。
- 普通业务备份流程。
- MFA独立备份流程。
- AI API Key重新配置。
- 通知权限重新授权。
- 旧应用重复通知处理。
- 卸载旧应用前的检查事项。
- 已验证及未验证的迁移场景。

### 24.3 AGENTS.md

增加国际化开发约束：

1. 新增用户可见文本必须使用AppLocalizations。
2. 不得直接在Widget中硬编码中英文界面文字。
3. 新增ARB Key必须同步维护所有已支持语言。
4. 不得修改自动生成的本地化文件。
5. 新增工具时必须提供本地化名称及描述。
6. 新增内置分类时必须提供稳定ID及本地化资源。
7. 不得将翻译文本作为数据库业务标识。
8. 不得自动翻译用户原始内容。
9. 不得为国际化新增远程翻译依赖。
10. 修改README时必须同步中英文版本。
11. 所有语言相关修改必须执行gen_l10n及专项测试。

---

## 二十五、V3.4.0最终验收标准

### 应用标识

1. Android正式包名为io.github.zgx.toolbox。
2. Android namespace及原生源码路径正确。
3. 当前运行配置中无意外遗留旧包名。
4. 原生插件正常。
5. 通知及权限功能正常。
6. iOS配置按实际支持范围完成检查及调整。
7. 提供旧包名数据迁移说明。
8. 旧版本合法备份仍能够按照实际兼容范围恢复。

### 仓库文档

9. README.md为完整英文文档。
10. README_CN.md为完整简体中文文档。
11. 两份文档具有正常语言切换链接。
12. 两份文档的功能、版本及安装说明一致。
13. README不存在虚假功能及测试状态。
14. 包名迁移风险已在文档说明。

### 应用国际化

15. 使用Flutter官方国际化机制。
16. 默认跟随系统语言。
17. 支持简体中文。
18. 支持英文。
19. 未支持语言具有明确回退策略。
20. 设置页面支持手动切换语言。
21. 语言切换后配置持久化。
22. 应用主要页面完整国际化。
23. 所有已有工具名称及描述国际化。
24. 系统内置分类国际化。
25. 日期时间及数量格式国际化。
26. 系统通知文本国际化。
27. AI界面及确认卡片国际化。
28. 原生应用显示名称国际化。
29. 原生权限说明按照平台能力国际化。
30. 英文界面无已知严重布局溢出。

### 数据及安全

31. 用户自定义分类保持原值。
32. 用户任务名称及描述保持原值。
33. 用户资产信息保持原值。
34. 用户知识文档保持原值。
35. 数据库业务标识保持稳定。
36. MFA密钥及算法语义未改变。
37. AI敏感数据保护未降低。
38. 原有备份格式保持兼容。
39. 不因语言切换产生重复任务或通知。
40. 不新增无关业务功能。

### 工程质量

41. flutter gen-l10n正常执行。
42. flutter analyze通过。
43. 核心自动化测试通过。
44. Android Release构建成功。
45. 所有未验证事项有明确说明。
46. 应用版本号更新为3.4.0。

---

## 二十六、最终交付报告

新增：

```text
V3.4.0_RELEASE_REPORT.md
```

记录：

1. 旧包名及新包名。
2. Android实际修改文件。
3. iOS实际修改文件。
4. 原生组件迁移结果。
5. 最终APK applicationId验证结果。
6. README双语言建设结果。
7. 实际支持Locale。
8. 国际化资源Key数量。
9. 已完成国际化页面数量。
10. 已完成国际化工具数量。
11. 尚未国际化的内容。
12. 系统分类本地化方式。
13. 语言配置存储方式。
14. 是否存在数据库结构变更。
15. 通知国际化实现方式。
16. AI语言处理方式。
17. 旧备份兼容性验证结果。
18. MFA迁移验证结果。
19. 静态分析结果。
20. 自动化测试结果。
21. Android Release构建结果。
22. APK文件大小。
23. 已知限制。
24. 尚未验证的原生及真机场景。

不得编造测试数量、翻译覆盖率及构建结果。

最终输出完整修改文件清单。

---

## 二十七、最终开发要求

请直接基于当前真实项目源码完成工具匣V3.4.0开发。

本次仅围绕：

1. 应用包名正式调整为io.github.zgx.toolbox。
2. 仓库默认英文README及简体中文版README。
3. 完整应用国际化及系统语言自动适配。

不执行V3.3.3全部性能专项计划。

不新增语音识别。

不新增日常工具。

不进行无关的架构重构。

不删除历史数据。

不破坏已有MFA及AI安全机制。

不将国际化语言显示值作为业务存储标识。

优先使用Flutter官方国际化方案。

确保应用未来可以通过增加语言资源文件方便地支持更多语言。

最终交付一个具备稳定应用标识、中英文仓库文档、中英文界面及可持续国际化能力的工具匣V3.4.0版本。