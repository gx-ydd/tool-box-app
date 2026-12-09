[English](README.md) | 简体中文

# 工具匣（ToolBox）

> 工作有序，生活有方。

工具匣是一款基于 Flutter 开发的**本地优先**个人效率与实用工具应用，集待办管理、
知识库、IT 资产、安全验证工具、开发与网络工具箱于一体，除 AI 对话外全部功能可离线使用。
任务、执行记录、聊天记录、资产与知识文档都保存在本机 SQLite，无需注册登录，也没有自有后端。

- **当前版本：** `3.4.1` —— 安全加固与国际化补全
- **应用包名 / Bundle ID：** `io.github.zgx.toolbox`
- **Dart 包名：** `zodiac`（为兼容现有源码保留，见「包名迁移」）
- **开源协议：** [MIT](LICENSE)

## 目录

1. [功能特性](#功能特性)
2. [支持的平台](#支持的平台)
3. [架构](#架构)
4. [技术栈](#技术栈)
5. [项目结构](#项目结构)
6. [本地开发](#本地开发)
7. [Android 构建](#android-构建)
8. [iOS 构建](#ios-构建)
9. [AI 服务配置](#ai-服务配置)
10. [隐私与安全](#隐私与安全)
11. [国际化](#国际化)
12. [包名迁移](#包名迁移)
13. [已知限制](#已知限制)
14. [开发规范](#开发规范)
15. [贡献指南](#贡献指南)
16. [许可证](#许可证)

## 功能特性

### 待办与提醒

- 新建、编辑、删除任务，包含标题、描述、分类、提醒时间与重复规则（不重复 / 每周 / 每月）。
- 19 个内置运维分类（SSL 证书更换、服务器/域名/云资源/软件授权续费、服务器与数据库巡检、
  数据备份检查、恢复演练、补丁、漏洞扫描、权限审计、凭证轮换、日志清理、网络巡检、
  应用健康检查、容量检查、灾备演练、其他），每个分类带图标、颜色与默认提醒策略。
- 待处理任务按**自然日**分组，支持折叠/展开与「全部展开 / 全部折叠」。
- 五种延迟提醒（10 分钟、1 小时、1 星期、1 个月、3 个月）与带操作按钮的系统本地通知。
- 「生成下次待办」「完成并生成下次待办」，适合时间不固定的重复性工作。
- 「全部任务」支持搜索、分类/状态/日期范围/重复类型筛选与分页。

### IT 资产

- 资产清单、到期时间跟踪与续费提醒。
- 控制台截图**本机** OCR（ML Kit 中文模型），图片不上传。
- 可选 AI 结构化识别文本，图片始终不离开设备。

### 知识库

- 最多 5 级分类、Markdown 文档、标签与收藏。
- 文档历史版本、草稿与附件。
- 全文检索；文档是否允许 AI 读取需逐篇显式开启。

### 安全工具

- TOTP 验证器（MFA）：扫码导入、分类、共享倒计时、设备生物识别解锁、
  后台/空闲自动锁定，以及独立的加密备份。
- 密码生成器、哈希计算（MD5 / SHA1 / SHA256 / SHA512）、二维码工具。

### 开发与网络工具

- JSON 格式化、Base64 编解码、URL 编解码、UUID 生成、时间戳转换、Cron 解析、
  JWT 解析、正则测试。
- DNS 查询、SSL 证书检测、HTTP 状态检测、TCP 端口检测、IPv4 子网计算。

### AI 助手

- 兼容任意 OpenAI Chat Completions 接口（可配置 Base URL、API Key、模型、温度、
  最大 Token、流式输出）。
- 本地任务查询类只读工具。
- 写操作走 `prepare_*` 操作计划：模型给出结构化改动，用户在原生确认卡片中确认后才写库；
  计划 30 分钟过期，目标记录在此期间被修改则拒绝执行。

### 全局

- 浅色 / 深色 / 跟随系统主题，Material 3 设计，状态同时用颜色、图标与文字区分。
- 支持英文与简体中文，默认跟随系统语言。
- 全局数据变更通知：任一写操作后所有列表重新查询 SQLite。

## 支持的平台

| 平台 | 支持情况 |
| --- | --- |
| Android | 支持（minSdk 24，compileSdk 37） |
| iOS | 支持（按 ML Kit 要求 iOS 15.5+） |
| Web / 桌面 | 不支持（`sqflite` 与本地通知面向移动端） |

仓库不包含应用截图与品牌 Logo 资源，桌面图标沿用 Flutter 模板生成的图标。

## 架构

```text
Presentation → Domain → Data
      ↘ App（装配）↙
        Core（基础设施，不依赖业务页面）
```

- 展示层不直接打开数据库、不写 SQL，Domain 服务不持有 `BuildContext`。
- 每类业务数据只有一个事实来源（任务状态只认 SQLite）。
- 安全相关代码集中在 `core/security` 与 `features/authenticator`；
  AI 出站只有一个出口（`OpenAiClient` + `AiOutboundGuard`）。
- 以上约束由 `test/architecture_guard_test.dart` 守住。

延伸阅读：[docs/MODULE_INDEX.md](docs/MODULE_INDEX.md)、
[ARCHITECTURE.md](ARCHITECTURE.md)、[DATABASE.md](DATABASE.md)、
[SECURITY.md](SECURITY.md)、[NOTIFICATION.md](NOTIFICATION.md)、[OCR.md](OCR.md)、
[AI_ASSISTANT.md](AI_ASSISTANT.md)、[BACKUP.md](BACKUP.md)、[MFA.md](MFA.md)、
[KNOWLEDGE_BASE.md](KNOWLEDGE_BASE.md)。

## 技术栈

| 能力 | 方案 |
| --- | --- |
| 框架 | Flutter 3.44.x / Dart 3.12.x |
| UI | Material 3 |
| 状态管理 | `flutter_riverpod` 3.x（`Notifier` + 不可变状态） |
| 路由 | `go_router` 18（`StatefulShellRoute.indexedStack`，三 Tab） |
| 数据库 | `sqflite`（手写 `toMap` / `fromMap`，schema v7） |
| 本地通知 | `flutter_local_notifications` + `timezone` / `flutter_timezone` |
| 网络（仅 AI） | `dio` + SSE 解析 |
| 配置 / 密钥 | `shared_preferences` / `flutter_secure_storage` |
| OCR / 条码 | `google_mlkit_text_recognition`、`google_mlkit_barcode_scanning` |
| 图片 | `image_picker` / `image_cropper` / `image` |
| 国际化 | `flutter_localizations` + `intl` + `gen_l10n`（ARB） |
| 其他 | `crypto`、`pointycastle`、`qr_flutter`、`flutter_markdown_plus` |

有意锁定版本：`google_mlkit_text_recognition` 0.17.x 与 `image_cropper` 12.x，
更高版本要求 Flutter ≥ 3.47，与当前 SDK 不兼容。

## 项目结构

```text
lib/
├── main.dart                 # 启动引导：语言、数据库、时区、存储、通知
├── app/
│   ├── app.dart              # MaterialApp.router、主题、国际化接入
│   ├── providers/            # 依赖装配，按模块拆分（app_providers 只做聚合导出）
│   ├── router/               # go_router 配置与路径常量
│   ├── theme/                # Material 3 主题与状态语义色
│   ├── shell/                # 全局 AI 悬浮入口
│   └── presentation/         # 主框架、通知协调器
├── core/
│   ├── constants/            # 常量与存储键
│   ├── database/             # 打开/迁移；schema/ 与 migrations/ 按版本维护
│   ├── exceptions/           # 统一异常模型
│   ├── localization/         # 语言解析、无上下文文案访问、context 扩展
│   ├── registry/             # 功能注册表及其本地化
│   ├── security/             # 加密、出站过滤、剪贴板、截屏保护
│   ├── services/             # 通知、存储、OCR、时区、系统设置跳转
│   ├── utils/                # 日期时间、ID、日志、校验、防抖
│   └── widgets/              # 通用加载/空态/错误态/弹窗
├── features/                 # tasks、assets、knowledge_base、authenticator、
│                             # ai_assistant、toolbox、workspace、backup、settings
└── l10n/
    ├── app_en.arb            # 模板（英文）
    ├── app_zh.arb            # 简体中文
    └── generated/            # gen_l10n 生成代码，禁止手工修改
```

## 本地开发

要求：Flutter 3.44.x（Dart 3.12.x），按需安装 Android SDK 或 Xcode。

```bash
flutter pub get
flutter gen-l10n          # 由 ARB 生成本地化代码（构建时也会执行）
flutter run
```

日常检查：

```bash
dart format .
flutter analyze
flutter test
```

## Android 构建

```bash
flutter build apk --release --split-per-abi
flutter build appbundle --release
```

- `namespace` 与 `applicationId` 均为 `io.github.zgx.toolbox`。
- `minSdk 24`、`compileSdk 37`、Java 17 并开启核心库脱糖（`flutter_local_notifications` 要求）。
- ML Kit 中文识别模型随应用打包。
- Release 构建目前沿用 Flutter 模板的 **debug 签名**，正式发布前需配置自有 keystore。

请以构建产物为准核对包名，不要只看 Gradle 配置：

```bash
$ANDROID_HOME/build-tools/<version>/aapt2 dump badging \
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk | head -1
```

## iOS 构建

```bash
flutter build ios --release
```

- Bundle Identifier：`io.github.zgx.toolbox`；测试 Target 使用
  `io.github.zgx.toolbox.RunnerTests`。
- 桌面名称通过 `ios/Runner/{en,zh-Hans}.lproj/InfoPlist.strings` 本地化
  （ToolBox / 工具匣），`CFBundleLocalizations` 声明 `en` 与 `zh-Hans`。
- 相机、相册与 Face ID 用途说明在同一批文件中本地化。
- 中文识别 Pod（`GoogleMLKit/TextRecognitionChinese`）未在当前环境验证；
  缺少时中文识别可能退化为拉丁模型。

## AI 服务配置

1. 打开 **设置 → AI 服务配置**。
2. 填写服务名称、Base URL（可带或不带 `/v1`）、API Key、模型、温度、最大 Token、
   超时，并选择是否启用流式输出与工具调用。
3. 保存前先点 **测试连接**。

说明：

- API Key 只保存在系统安全存储，不写入 SQLite 与日志。
- 所有模型请求都经过统一客户端与出站过滤器：命中凭证特征的用户输入会被阻止，
  业务数据会先脱敏再发送。
- 不支持工具调用时会降级为「注入本地任务摘要」模式，该模式不具备写操作能力。

## 隐私与安全

- 核心业务数据（任务、资产、知识文档、聊天记录、偏好）保存在应用沙盒内的本地 SQLite。
- OCR 全程本机执行，图片不上传，导入后也不保留原图。
- TOTP 离线生成。MFA 密钥保存在系统安全存储，不进入普通备份，且需通过本机身份验证才能访问。
- 网络工具（DNS、SSL、HTTP、TCP）只访问你输入的地址。
- AI 助手会把数据发送到**你配置的服务地址**：只发送你确认过的文本，绝不发送图片；
  敏感页面不进入 AI 上下文。
- 备份分为普通业务备份与独立的 MFA 加密备份，均使用 AES-256-GCM + PBKDF2；
  普通备份有意排除 MFA 密钥与 API Key。
- Android 系统备份对本应用整体关闭，换机请使用应用内加密备份。
- 本应用未经过第三方安全认证。

## 国际化

- 支持语言：**英文（`en`）** 与 **简体中文（`zh`）**。
- 默认跟随系统语言；可在 **设置 → 语言** 手动指定，偏好保存在 `app.locale` 配置项。
- 按系统语言列表顺序、以语言代码匹配：`zh_TW` / `zh_HK` 明确回退到简体中文，
  不支持的语言回退英文。
- 切换语言立即生效：无需重启、不重建数据库、不重新生成任务与通知。
- 内置分类与工具名称按**稳定 ID** 在显示时翻译；
  **用户创建的内容（任务标题、自定义分类、文档、标签、资产名称）永不翻译。**
- 日期与数字按当前语言显示；12/24 小时制跟随系统设置，而不是按语言硬编码。
- 本地通知使用注册时刻的生效语言。

详见 [docs/INTERNATIONALIZATION.md](docs/INTERNATIONALIZATION.md)。

## 包名迁移

V3.4.0 将应用包名从 `com.example.zodiac` 改为 `io.github.zgx.toolbox`。
Android 与 iOS 会把它当作**另一个应用**：不能覆盖安装，也读不到旧应用的私有数据。

迁移步骤（有意设计为手动）：

1. 在**旧版本**中导出普通业务加密备份与独立的 MFA 备份，记住两个密码。
2. 安装新版本。
3. 先导入普通业务备份，再导入 MFA 备份。
4. 重新填写 AI 服务地址、模型与 API Key。
5. 重新授予通知、精确闹钟、相机、相册与生物识别权限，并让应用重新调度提醒。
6. 核对任务、资产、文档、附件与 MFA 验证码无误后，再卸载旧版本。

历史备份文件仍可导入：备份头记录了创建它的应用版本，解密时使用头里记录的版本
（而不是当前版本）重建认证数据。

详见 [docs/PACKAGE_MIGRATION.md](docs/PACKAGE_MIGRATION.md)。

## 已知限制

- **提醒送达无法保证**：系统强制停止、关闭通知权限、厂商电池策略、未授予精确闹钟权限、
  iOS 待调度通知上限都可能导致延迟或丢失；应用内会提示权限状态并提供健康检查页。
- **「已注册」不等于「已送达」**：健康页统计的是交给系统的通知数量。
- **厂商后台限制无法检测**：无法判断时显示「未知」，不伪造结论。
- **通知操作会打开应用**：未实现纯后台静默处理。
- **AI 依赖网络与第三方服务**：失败会在界面提示，不影响任务管理。
- **AI 写操作需要确认**，计划 30 分钟过期。
- **未实现批量修改任务**（单条修改支持 `scope=series`）。
- **不支持 Web 与桌面端。**
- **未配置正式签名**（当前为 debug 签名）。
- **OCR 质量取决于截图**，表格还原为启发式算法，合并单元格需人工修正。
- **AI 字段映射仍可能出错**，必须人工核对预览页。
- **不保存原始图片**，复核需重新截图。
- **部分界面尚未翻译**：V3.4.0 已覆盖应用框架、待办、工作页、知识库首页、设置、
  功能注册表、内置分类、通知与错误映射；资产 OCR 流程、MFA 详情、AI 聊天内部、
  知识编辑等深层页面仍显示中文源文案，后续计划见
  [docs/INTERNATIONALIZATION.md](docs/INTERNATIONALIZATION.md)。

## 开发规范

- 先读 [AGENTS.md](AGENTS.md)，它是唯一的全局开发约束。
- 更名不得改动数据库文件名、通知渠道 ID、安全存储前缀与备份格式版本。
- 用户可见文案必须来自 `AppLocalizations`（Widget 用 `context.l10n`，
  服务层用 `AppL10n.strings`），禁止硬编码界面文字。
- 修改 ARB 后必须重新执行 `flutter gen-l10n`；禁止手工修改 `lib/l10n/generated/*`。
- 合并前 `dart format .`、`flutter analyze`、`flutter test` 必须全部通过。

## 贡献指南

1. 先提 Issue 说明问题或建议。
2. 新建分支，保持改动聚焦，遵循现有分层规则。
3. 补充或更新测试，不得删除、放宽既有断言。
4. 更新 `CHANGELOG.md` 与受影响的模块文档。
5. 跑完整门禁：`dart format .`、`flutter analyze`、`flutter test`。

## 许可证

本项目基于 [MIT 协议](LICENSE) 开源。

Copyright (c) 2026 gx-ydd

你可以自由使用、复制、修改、合并、发布、分发、再许可和销售本软件的副本，
唯一要求是在所有副本或主要部分中保留上述版权声明与本许可声明。本软件按
「原样」提供，不附带任何形式的担保。

需要注意：MIT 协议只覆盖本仓库自身的源码。`pubspec.yaml` 中的第三方依赖仍遵循
各自的协议；应用名称、图标等品牌资源不随源码一并授权，请勿以暗示官方背书的方式使用。
