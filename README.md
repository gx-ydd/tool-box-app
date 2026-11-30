# zodiac

基于 Flutter 的跨平台客户端工程。本文档说明项目的技术选型、架构设计与工程约定（非业务功能说明）。

## 技术选型

### 基础环境

| 项目 | 选型 | 说明 |
| --- | --- | --- |
| 框架 | Flutter（stable 渠道） | 一套代码构建 Android / iOS / Web 三端 |
| 语言 / SDK | Dart `^3.12.2` | 见 `pubspec.yaml` 的 `environment.sdk` |
| UI 风格 | Material 3 | `ThemeData(useMaterial3: true)` |
| 国际化 | `flutter_localizations` + gen-l10n | `pubspec.yaml` 开启 `generate: true` |
| 静态检查 | `flutter_lints` | 基于官方 `flutter_lints/flutter.yaml`，见 `analysis_options.yaml` |

### 核心能力

| 领域 | 技术 | 版本 | 用途 |
| --- | --- | --- | --- |
| 状态管理 | `provider` | `^6.1.5+1` | `ChangeNotifier` + `Consumer` 驱动 UI 刷新（项目**实际采用**方案） |
| 网络请求 | `dio` | `^5.10.0` | 封装统一 `HttpClient` 单例，含超时、拦截器、日志 |
| 屏幕适配 | `flutter_screenutil` | `^5.9.3` | 设计稿 375×812，统一用 `.w / .h / .r / .sp` 适配 |
| 本地存储 | `shared_preferences` | `^2.5.3` | 轻量键值存储，封装为 `SpUtils` |
| 安全存储 | `flutter_secure_storage` | `^10.3.1` | 敏感信息加密存储 |
| 下拉刷新 | `pull_to_refresh` | `^2.0.0` | 列表下拉刷新 / 上拉加载 |
| 轮播图 | `flutter_swiper_view` | `^1.1.8` | 首页 Banner 轮播 |
| 图片加载 | `cached_network_image` | `^3.4.1` | 网络图片缓存 |
| 矢量图 | `flutter_svg` | `^2.3.0` | SVG 图标渲染 |
| HTML 处理 | `html_unescape` + `html` | `^2.0.0` | 转义还原与富文本纯文本提取（`HtmlText`） |
| 提示 | `fluttertoast` | `^9.1.0` | 轻提示 |
| 设备信息 | `device_info_plus` / `package_info_plus` | `^13.2.0` / `^10.0.0` | 设备与 App 版本信息 |
| 文件 / 媒体 | `path_provider` / `image_picker` | `^2.1.5` / `^1.2.2` | 文件路径、图片选择 |
| 系统交互 | `permission_handler` / `url_launcher` | `^12.0.1` / `^6.3.2` | 权限申请、外部链接跳转 |
| 网络状态 | `connectivity_plus` | `^7.2.0` | 网络连通性检测 |
| 日志 | `logger` | `^2.6.1` | 结构化日志 |

### 工程工具（dev_dependencies）

| 技术 | 版本 | 用途 |
| --- | --- | --- |
| `build_runner` | `^2.15.0` | 代码生成执行器 |
| `json_serializable` / `json_annotation` | `^6.14.0` / `^4.12.0` | JSON 序列化注解与生成 |
| `freezed` / `freezed_annotation` | `^3.2.5` / `^3.1.0` | 不可变数据类与联合类型生成 |
| `flutter_launcher_icons` | `^0.14.4` | 应用图标生成 |
| `flutter_native_splash` | `^2.4.6` | 启动页生成 |

> **说明**：`go_router`、`flutter_riverpod`、`pretty_dio_logger` 及上述代码生成工具（`build_runner` / `json_serializable` / `freezed`）虽在 `pubspec.yaml` 中声明，但当前代码**尚未使用**：路由为手写 `Navigator`，状态管理为 `provider`，模型为手写 `fromJson`/`toJson`，网络日志为自研拦截器。新增功能默认沿用现有方案。

## 架构设计

采用 **Page → ViewModel → HttpClient → Repository** 的单向分层：

```
UI (Page/Widget)
   │  读取状态、触发交互
   ▼
ViewModel (ChangeNotifier)  ── notifyListeners() ──▶ UI 重建
   │  调用网络 / 处理业务
   ▼
HttpClient (Dio 单例 + 拦截器)
   │  请求 / 响应
   ▼
Repository (数据模型 fromJson / toJson)
```

### 目录结构

```
lib/
├── main.dart          # 入口：ScreenUtilInit + MaterialApp
├── common_ui/         # 公共 UI 组件（通用输入框/按钮、HtmlText、底部导航）
├── http/              # 网络层：HttpClient、BaseRspModel、响应拦截器、Cookie 拦截器
├── repository/        # 数据模型（手写序列化）
├── route/             # 路由常量与跳转工具（RoutePath / Routes / RouteUtils）
├── utils/             # 常量、本地存储、字符串等工具
└── pages/             # 页面模块（page + vm 成对组织）
```

### 关键设计

- **网络层**：`HttpClient.instance` 全局单例，统一 `baseUrl`、超时（15s）、请求头与日志；`RspInterceptor` 统一处理业务错误码，`CookieInterceptor` 自动维护登录 Cookie。
- **路由**：手写 `Routes.generateRoute` + `RoutePath` 常量 + `RouteUtils`（全局 `navigatorKey`，支持脱离 `context` 跳转）。
- **适配**：全文使用 `flutter_screenutil` 的 `.w/.h/.r/.sp`，保证多端一致。

## 快速开始

### 环境要求

- Flutter SDK（stable，对应 Dart `^3.12.2`）
- 已配置 Android SDK / Xcode 之一，或使用 Web/Chrome 运行

### 常用命令

```bash
flutter pub get                 # 安装依赖
flutter run                     # 运行（默认设备）
flutter run -d chrome           # 以 Web 方式运行
flutter analyze                 # 静态分析
flutter test                    # 运行测试
flutter build apk --release     # 构建 Android 包
flutter build ios --release     # 构建 iOS 包
flutter build web --release     # 构建 Web

# 代码生成（若启用了 freezed/json 注解后使用）
dart run build_runner build --delete-conflicting-outputs
```

## 开发约定

- **状态管理**：页面用 `ChangeNotifierProvider` 提供 `ViewModel`，`Consumer` 订阅；`ViewModel` 混入 `ChangeNotifier`，数据变更后调用 `notifyListeners()`。
- **数据模型**：置于 `repository/`，手写 `fromJson` / `toJson`，字段多用可空类型并做空值保护。
- **尺寸单位**：一律使用 `.w/.h/.r/.sp`，禁止硬编码像素。
- **命名**：类名 `UpperCamelCase`，变量/方法 `lowerCamelCase`，私有成员下划线前缀；注释以中文为主。
- **提交前**：运行 `flutter analyze`，确保无新增告警。

## 已知问题

- `fluttertoast`、`html_unescape` 位于 `dev_dependencies`，但运行时代码直接使用；`html_text.dart` 依赖的 `html` 包未在 `pubspec.yaml` 显式声明（依赖传递引入）。建议后续迁移至 `dependencies` 并显式声明 `html`。
- 部分页面为占位实现（如 `web_view_page.dart` 未真正加载网页、`knowledge_detail_tab_page.dart` 为空文件）。
- 应用标题与主题色仍为脚手架默认值，尚未品牌化。
