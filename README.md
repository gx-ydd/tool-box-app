# 运维任务（zodiac）

一款基于 Flutter 的轻量级个人运维任务管理工具，用于记录日常巡检、服务器维护、证书续期、系统检查、数据备份等运维工作。

V1.0 采用**本地优先（local-first）**架构：任务、执行记录与聊天记录全部保存在本机 SQLite，除 AI 对话外所有功能均可离线使用；不需要注册登录，不依赖自有后端。

---

## 1. 功能清单（V1.0 实际完成）

### 任务管理

- 新增 / 编辑 / 删除任务，任务包含标题、描述、提醒时间、重复类型与重复规则。
- 三种重复类型：不重复、每周（指定星期几）、每月（指定日期）。
- 每月 31 日等不存在日期自动收敛到当月最后一天，之后月份仍按原始日期计算。
- 任务状态：待处理、已延迟、已完成、已取消；逾期由当前时间动态计算，不持久化。
- 「待处理」列表按分组展示，支持下拉刷新与「加载更多」分页。
- 「待处理」列表按分组展示，支持下拉刷新与「加载更多」分页。
- 「全部任务」列表支持数据库分页（每页 20 条）、标题/描述搜索、状态筛选、日期范围筛选、重复类型筛选、按提醒/完成时间排序。
- 任务详情页展示基础信息、各时间字段与完整操作轨迹。

### 提醒与周期

- 系统本地通知：即使 App 在后台或进程被回收，也会由系统闹钟触发提醒。
- 通知内置三个操作：已处理 / 稍后提醒 / 查看任务。
- 五种延迟选项：10 分钟、1 小时、1 星期、1 个月、3 个月；月按自然月计算。
- 延迟只改变本次执行记录的提醒时间，不改变周期规则。
- 周期任务按时间滚动生成独立的执行记录；上一周期未处理时保留两条记录，互不覆盖。
- 支持「停止重复提醒」，终止后续周期生成，当前待处理记录仍可处理。
- App 启动 / 回到前台时自动补齐执行记录并校准系统通知，清理残留通知。

### AI 助手

- 兼容 OpenAI Chat Completions 协议的任意服务（官方 OpenAI、DeepSeek、自建网关等）。
- 支持流式输出、Markdown 渲染、停止生成、重新生成、消息复制、历史会话管理。
- 通过 **Tool Calling** 读取本地任务：今日/明日/指定日期/日期区间/逾期/待处理/关键词搜索/统计/周期计划推算。
- 模型不支持 Tool Calling 时自动降级为「本地任务摘要注入」模式。
- API Key 仅保存在系统安全存储，日志输出前脱敏。
- V1.0 中 AI 只读：不能创建、修改、删除或完成任务。

### 其他

- 浅色 / 深色 / 跟随系统主题，默认简体中文。
- Material 3 设计，状态同时使用颜色、图标与文字区分。
- 加载 / 空数据 / 失败 / 二次确认等状态完整覆盖。

---

## 2. 运行环境

| 项目 | 版本 |
| --- | --- |
| Flutter | 3.44.4（stable） |
| Dart | 3.12.2 |
| Android | minSdk 24，compileSdk 37 |
| iOS | 13.0+ |

## 3. 启动方式

```bash
flutter pub get
flutter run
```

指定设备：

```bash
flutter devices
flutter run -d <deviceId>
```

## 4. 使用说明

1. 首次启动进入「待处理」页，点击右下角「新建任务」。
2. 填写标题、描述，选择提醒日期与时间，按需选择每周/每月重复。
3. 保存后会自动注册系统通知；首次需要授予通知权限（首页横幅与设置页均可申请）。
4. 「全部任务」页可检索全部历史记录；「AI 助手」页需要先配置 AI 服务。
5. 设置 → AI 服务配置：填写服务名称、Base URL（可带或不带 `/v1`）、API Key、模型，可先「测试连接」。

## 5. 常用命令

```bash
dart format .          # 格式化
flutter analyze        # 静态分析
flutter test           # 单元与组件测试
flutter build apk --debug
flutter build ios --simulator --no-codesign
```

## 6. 目录结构

```text
lib/
├── main.dart                     # 启动引导：数据库/时区/存储/通知初始化
├── app/
│   ├── app.dart                  # MaterialApp.router、主题、本地化
│   ├── providers/app_providers.dart   # 依赖注入（数据库、DAO、服务、AI）
│   ├── router/                   # go_router 配置与路径常量
│   ├── theme/                    # Material 3 主题与状态语义色
│   └── presentation/             # 主框架、通知与生命周期协调器
├── core/
│   ├── constants/                # 常量、文案、存储键
│   ├── database/                 # SQLite 建表与迁移
│   ├── exceptions/               # 统一异常模型
│   ├── services/                 # 通知、时区、配置、安全存储
│   ├── utils/                    # 日期、ID、日志、校验、防抖、平台
│   └── widgets/                  # 通用加载/空态/错误态/弹窗/提示
└── features/
    ├── home/                     # Tab1 待处理任务
    ├── tasks/
    │   ├── data/                 # models / dao / repositories
    │   ├── domain/services/      # 周期计算、滚动调度、业务服务、分组
    │   └── presentation/         # 页面、providers、组件
    ├── ai_assistant/
    │   ├── data/                 # 会话模型、DAO、配置仓储
    │   ├── domain/               # OpenAI 客户端、工具注册、对话引擎、提示词
    │   └── presentation/         # 聊天页、配置页、providers
    └── settings/                 # 设置页与主题状态
test/
├── helpers/test_env.dart         # 内存数据库 + 假通知服务的测试环境
├── date_time_utils_test.dart
├── recurrence_service_test.dart
├── pending_grouper_test.dart
├── task_service_test.dart
├── task_repository_test.dart
├── ai_assistant_test.dart
├── openai_client_test.dart
├── pending_page_test.dart
└── widgets_test.dart
```

## 7. 技术选型

| 能力 | 方案 |
| --- | --- |
| 框架 | Flutter + Dart 3 |
| UI | Material 3 |
| 状态管理 | `flutter_riverpod`（`Notifier` / `NotifierProvider`） |
| 路由 | `go_router`（`StatefulShellRoute.indexedStack` 三 Tab） |
| 数据库 | `sqflite` + `path` / `path_provider` |
| 本地通知 | `flutter_local_notifications` + `timezone` / `flutter_timezone` |
| 网络 | `dio`（SSE 流式解析） |
| 配置 / 密钥 | `shared_preferences` / `flutter_secure_storage` |
| 其他 | `intl`、`logger`、`uuid`、`flutter_markdown_plus` |

### 与原任务说明的差异（及原因）

1. **`flutter_markdown` → `flutter_markdown_plus`**：官方包已停止维护并标记由后者替代。
2. **未启用 `gen-l10n`**：V1.0 文案统一集中在 `core/constants/app_strings.dart`，并通过 `flutter_localizations` 提供中英文本地化能力。避免同时维护 ARB 与常量两份文案；后续接入 ARB 时只需替换取值层。
3. **通知按钮统一打开界面**：Android `showsUserInterface = true`、iOS `foreground`。这样所有操作都在前台 isolate 内完成写库，避免后台 isolate 需要额外注册插件、以及并发写库带来的重复处理风险；代价是点击按钮会打开 App（符合需求中「可进入专用弹窗」的描述）。
4. **新增 `notification_state` 字段**：任务说明要求「通知调度失败时记录失败状态并支持重试」，因此在执行记录上增加该字段（见 `DATABASE.md`）。

## 8. 数据库

见 [DATABASE.md](DATABASE.md)。核心是「任务定义」与「任务执行记录」分离，保证周期任务的历史记录独立、可统计。

## 9. 通知机制

见 [NOTIFICATION.md](NOTIFICATION.md)。

## 10. 架构说明

见 [ARCHITECTURE.md](ARCHITECTURE.md)。

## 11. 编译与测试结果

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 依赖解析 | `flutter pub get` | 通过 |
| 格式化 | `dart format .` | 通过 |
| 静态分析 | `flutter analyze` | 通过，0 error / 0 warning |
| 单元与组件测试 | `flutter test` | 90 个用例全部通过 |

测试覆盖：每周/每月重复计算、月末与闰年、自然月延迟、任务状态与逾期判定、创建/完成/延迟/删除/停止重复、周期记录滚动与去重、通知调度失败降级、SQLite CRUD、分页/搜索/筛选/排序、AI 本地查询与工具参数解析、OpenAI 流式与异常映射、任务卡片渲染。

Android / iOS 构建验证结果见 `CHANGELOG.md` 的「验证记录」。

## 12. 已知限制

- **通知送达不保证 100% 准时**：系统强制停止应用、关闭通知权限、Android 电池优化/后台限制、未授予精确闹钟权限、iOS 待调度通知上限（64 条）等情况下，提醒可能延迟或不送达。App 内会提示权限状态。
- **通知操作会打开 App**：见上文技术差异说明；未实现纯后台静默完成。
- **AI 依赖网络与第三方服务**：服务不可用、限流、余额不足时会以中文错误提示，不影响任务管理功能。
- **AI 只读**：自然语言创建/修改任务、云端同步、多用户协作均不在 V1.0 范围。
- **Web / 桌面端不支持**：`sqflite` 与本地通知面向 Android/iOS，其他平台未做适配。
- **未做签名配置**：Release 构建沿用 Flutter 模板的 debug 签名，正式发布需替换为自有签名。

## 13. 版本记录

见 [CHANGELOG.md](CHANGELOG.md)。
