# AGENTS.md — zodiac 项目协作开发指引

> 本文档供 AI 助手与开发者协作时快速理解项目结构与约定。修改代码前请先阅读。

## 1. 项目概览

- **项目名**：`zodiac`
- **类型**：Flutter App（Android / iOS / Web 三端）
- **业务**：「玩 Android」（wanandroid.com）第三方客户端，包含首页文章、热门搜索、知识体系、个人中心、登录/注册等模块。
- **后端接口**：`https://wanandroid.com`（定义在 `lib/http/http_client.dart` 的 `baseUrl`）。
- **Dart SDK**：`^3.12.2`，Material 3，启用 `flutter gen-l10n`（`generate: true`）。
- **设计稿尺寸**：375 × 812（`ScreenUtilInit` 的 `designSize`），所有尺寸用 `.w / .h / .r / .sp` 适配。

## 2. 目录结构

```
lib/
├── main.dart                  # 入口：ScreenUtilInit + MaterialApp，initialRoute = RoutePath.tab
├── common_ui/                 # 公共 UI 组件
│   ├── common_style.dart      # commonInput / whiteBorderButton 等通用组件
│   ├── html_text.dart         # HtmlText：去除 HTML 标签后显示纯文本
│   └── navigation/            # 底部导航栏封装（NavigationBarWidget + NavigationBarItem）
├── http/                      # 网络层
│   ├── http_client.dart       # HttpClient 单例，封装 get/post/postForm/put/delete/upload/download
│   ├── base_rsp_model.dart    # BaseRspModel<T> 统一响应模型
│   ├── rsp_interceptor.dart   # 业务错误码拦截器（统一 Toast + reject）
│   └── CookieInterceptor.dart # Cookie 存取（登录时保存 Set-Cookie，请求时带上）
├── repository/                # 数据模型（手写 fromJson / toJson）
├── route/
│   ├── routes.dart            # Routes.generateRoute + RoutePath 路由常量
│   └── route_utils.dart       # RouteUtils：push/pop/pushNamed 等跳转封装 + navigatorKey
├── utils/
│   ├── constants.dart         # SharedPreferences 的 key 常量
│   ├── sp_utils.dart          # SpUtils：本地持久化封装（含对象/对象列表存取）
│   └── string_utils.dart      # 字符串工具
└── pages/                     # 按功能模块划分，每个模块 = page + vm
    ├── auth/                  # login_page/login_vm、register_page/register_vm
    ├── home/                  # home_page/home_vm（首页 Banner + 文章列表）
    ├── hot_key/               # hot_key_page/hot_key_vm（热词 + 常用网站）
    ├── knowledge/             # knowledge_page/knowledge_vm + detail/（详情，占位）
    ├── personal/              # personal_page（个人中心，无独立 VM）
    ├── tab_page.dart          # 主框架：IndexedStack + BottomNavigationBar（4 个 Tab）
    └── web_view_page.dart     # 网页页（当前为占位实现）
```

## 3. 架构与分层约定

采用 **Page → ViewModel → HttpClient → Repository(数据模型)** 的单向分层：

- **Page（`xxx_page.dart`）**：`StatefulWidget` + `_XxxPageState`。在 State 中持有 `ViewModel` 实例，`initState` 里发起初始请求，用 `ChangeNotifierProvider(create: (_) => viewModel)` 包裹 UI，用 `Consumer<XxxViewModel>` 订阅数据变化重建界面。
- **ViewModel（`xxx_vm.dart`）**：`with ChangeNotifier`（或 `extends ChangeNotifier`），持有页面状态，调用 `HttpClient` 拿数据后 `notifyListeners()`。见 `home_vm.dart` / `hot_key_vm.dart`。
- **Repository（`repository/`）**：纯数据模型，手写 `XxxData.fromJson(dynamic json)` 构造器与 `toJson()`。命名习惯：外层响应类 + 内部类（如 `HomeListData` → `Data` → `HomeListItem` → `HomeListTag`）。
- **HTTP（`http/`）**：全局单例 `HttpClient.instance`，统一处理 baseUrl、超时、Header、业务错误码与 Cookie。

> ⚠️ 状态管理实际用的是 **provider + ChangeNotifier**。`pubspec.yaml` 虽引入了 `flutter_riverpod`、`go_router`、`freezed`、`json_serializable`，但**代码中均未使用**。新增功能请沿用现有 provider 方案，除非用户明确要求迁移。

## 4. 网络层用法

统一响应结构为 `{ errorCode, errorMsg, data }`，`errorCode == 0` 表示成功。

```dart
// GET 请求 + converter 映射数据模型
final result = await HttpClient.instance.get<HomeBannerData>(
  '/banner/json',
  converter: (data) => HomeBannerData.fromJson(data as Map<String, dynamic>),
);
final list = result.data; // List<BannerData>

// POST 表单（登录/注册用）
await HttpClient.instance.postForm<LoginRspData>(
  '/user/login',
  data: {'username': username, 'password': password},
  converter: (data) => LoginRspData.fromJson(data),
);
```

- `RspInterceptor` 会对非 0 业务码统一 `Fluttertoast.showToast` 并 `reject`（产生 `ApiException`）；`passErrorCodes`（-1001、10001）放行给 ViewModel 自行处理。
- ViewModel 里如需捕获错误，用 `on ApiException catch (e)`，见 `register_vm.dart`。
- `CookieInterceptor` 在登录响应中保存 `Set-Cookie`，后续请求自动带上 Cookie（玩安卓的收藏等操作依赖 Cookie）。
- 请求/响应日志在 `kDebugMode` 下由内置拦截器打印。

## 5. 路由用法

- 路由常量集中在 `RoutePath`（`routes.dart`）：`tab='/'`、`webViewPage`、`login`、`register`。
- 命名路由：用 `RouteUtils.pushForNamed(context, RoutePath.login)`；无需 context 时用 `RouteUtils.navigator.pushNamed(...)`（全局 `navigatorKey`）。
- 直接推页面：`RouteUtils.push(context, SomePage())`。
- 新增页面：① 在 `RoutePath` 加常量；② 在 `Routes.generateRoute` 的 switch 加 case；③ 如为 Tab 则在 `tab_page.dart` 的 `pages` 列表加页面。

## 6. 本地存储

- 统一用 `SpUtils`（`utils/sp_utils.dart`），支持基本类型、`List<String>`、对象、对象列表（传入 `toJson` / `fromJson`）。
- key 定义在 `Constants`（`constants.dart`）：`UESR_INFO_KEY`（登录信息）、`SP_COOKIE_LIST`（Cookie 列表）。注意 `UESR_INFO_KEY` 现有拼写（UESR），改动需同步所有引用。
- 登录信息保存示例见 `login_page.dart`：`SpUtils.saveObject(Constants.UESR_INFO_KEY, logRes, (v) => v.toJson())`。

## 7. 新增功能模块标准流程

1. 在 `repository/` 新建数据模型（手写 `fromJson` / `toJson`）。
2. 在 `http_client.dart` 确认接口路径，用 `HttpClient.instance.get/post` + `converter` 请求。
3. 在模块目录新建 `xxx_vm.dart`（`with ChangeNotifier`，持有状态与请求方法，结束后 `notifyListeners()`）。
4. 新建 `xxx_page.dart`（`ChangeNotifierProvider` + `Consumer`），尺寸用 `.w/.h/.r/.sp`。
5. 如需独立路由，补 `RoutePath` 常量和 `Routes.generateRoute` 的 case；如需 Tab，补 `tab_page.dart`。
6. 图标放 `assets/icons/`，并在 `pubspec.yaml` 的 `flutter.assets` 中确认目录已包含（当前为 `assets/icons/`）。

## 8. 常用命令

```bash
flutter pub get          # 拉取依赖
flutter run              # 运行
flutter analyze          # 静态分析
flutter test             # 运行测试（test/widget_test.dart）
dart run build_runner build --delete-conflicting-outputs  # 代码生成（当前未启用 freezed/json 注解）
```

## 9. 已知问题 / 技术债（供参考，非本次改动范围）

- `fluttertoast`、`html_unescape` 被放在 `dev_dependencies`，但运行时代码（`lib/`）中直接使用；`html_text.dart` 还引用了 `package:html/parser.dart`（`html` 未在 pubspec 中显式声明，目前靠传递依赖）。建议后续移至 `dependencies` 并显式声明 `html`。
- `pages/knowledge/detail/knowledge_detail_tab_page.dart` 为空文件（占位）。
- `web_view_page.dart` 的 `url` 字段未真正加载网页（无 webview 插件，当前为占位 UI）。
- `main.dart` 中 `MaterialApp.title` 仍为 `'Flutter Demo'`，主题 seedColor 为 `deepPurple`，尚未品牌化。
- 仓库目前未初始化 Git（无 `.git` 目录）。

## 10. 编码规范

- 遵循 `analysis_options.yaml`（`flutter_lints/flutter.yaml`）。
- 中文注释为主；类名 `UpperCamelCase`，变量/方法 `lowerCamelCase`，私有成员下划线开头。
- 数据模型字段多用可空类型（`String?` / `num?` / `int?`），解析时做空值保护。
- 修改后运行 `flutter analyze` 确认无新增告警。
