# AGENTS.md

> 本文件定义本项目的 AI 协作与工程规范。
> **注意**：第 2、3 章描述的是推荐架构，与本项目**当前实际实现存在差异**，落地前请先阅读文末「附录 A：项目现状对照」。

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

> 第 2、3 章为**推荐架构**。下表为本项目 `zodiac` 的真实实现。**在项目完成架构迁移前，新增/修改代码一律以「实际实现」列为准**，避免误用未落地的技术导致编译失败或行为异常。

| 维度 | 规范推荐 | 项目实际实现 | 落地状态 |
| --- | --- | --- | --- |
| 状态管理 | Riverpod | `provider` + `ChangeNotifier`（页面用 `ChangeNotifierProvider` + `Consumer`） | ⚠️ 不一致，以 provider 为准 |
| 路由管理 | go_router | 手写 `Routes.generateRoute` + `RoutePath` 常量 + `RouteUtils`（全局 navigatorKey） | ⚠️ 不一致，以手写路由为准 |
| 数据模型 | Freezed / json_serializable | 手写 `fromJson` / `toJson`（`lib/repository/`） | ⚠️ 不一致，以手写模型为准 |
| 目录结构 | Feature First（`features/` + `core/` + `shared/`） | `pages/` + `http/` + `repository/` + `route/` + `utils/` + `common_ui/` | ⚠️ 不一致，以现有目录为准 |
| 网络请求 | Dio | Dio，封装为 `HttpClient.instance` 单例 + 拦截器（`RspInterceptor` / `CookieInterceptor`） | ✅ 一致 |
| 本地存储 | shared_preferences | `SpUtils`（shared_preferences 封装） | ✅ 一致 |
| 安全存储 | flutter_secure_storage | 已引入依赖，当前未实际使用 | ➖ 已声明未使用 |
| 国际化 | flutter_localizations / intl | 已开启 `generate: true`，尚无 `l10n` 资源 | ➖ 未启用业务 |
| 代码检查 | flutter_lints | `analysis_options.yaml` 启用 `flutter_lints/flutter.yaml` | ✅ 一致 |
| 测试框架 | flutter_test | `test/widget_test.dart`（脚手架默认） | ✅ 一致 |
| 屏幕适配 | 规范未提及 | `flutter_screenutil`，设计稿 375×812，尺寸用 `.w/.h/.r/.sp` | ➕ 项目特有约定 |
| 后端地址 | 规范未提及 | `https://wanandroid.com`（`lib/http/http_client.dart` 的 `baseUrl`） | ➕ 项目特有 |

**其他已声明但未使用的依赖**：`go_router`、`flutter_riverpod`、`pretty_dio_logger`、`freezed`、`freezed_annotation`、`json_annotation`、`json_serializable`、`build_runner`。在明确迁移前，不要假设这些库已在使用。

**已知技术债**（详见 README「已知问题」）：
- `fluttertoast`、`html_unescape` 位于 `dev_dependencies` 但运行时代码直接使用；`html` 包未显式声明（靠传递依赖）。
- `pages/knowledge/detail/knowledge_detail_tab_page.dart` 为空文件；`web_view_page.dart` 的 `url` 未真正加载网页。
- 仓库尚未初始化 Git。
