# 功能开发指南

> 每种场景都给出**基于本项目真实代码**的最小步骤与示例，
> 不提供与实际架构无关的伪代码。开始前请先读 `AGENTS.md` 与
> `docs/SERVICE_CATALOG.md`，确认能力是否已存在。

---

## 1. 新增一个离线小工具

以「新增一个 URL 参数解析器」为例。

**目录**

```text
lib/features/toolbox/developer_tools/url_param_parser/
├── url_param_parser_page.dart
└── url_param_parser_service.dart
```

**业务逻辑（纯 Dart，无 Flutter 依赖）**

```dart
// url_param_parser_service.dart
class UrlParamParserService {
  const UrlParamParserService();

  Map<String, String> parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) throw const AppException(AppErrorType.validation, 'URL 格式不正确');
    return uri.queryParameters;
  }
}
```

**页面（复用公共工具组件，不自己写 Scaffold 布局）**

```dart
// url_param_parser_page.dart
class UrlParamParserPage extends StatefulWidget {
  const UrlParamParserPage({super.key});
  @override
  State<UrlParamParserPage> createState() => _UrlParamParserPageState();
}

class _UrlParamParserPageState extends State<UrlParamParserPage> {
  final _input = TextEditingController();
  String _output = '';

  @override
  void dispose() {
    _input.dispose();   // controller 必须由创建者释放
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ToolPageScaffold(
    title: 'URL 参数解析',
    subtitle: '拆解 query 参数，不做任何网络请求',
    children: <Widget>[
      ToolInputCard(controller: _input, label: 'URL', hint: 'https://a.com?x=1'),
      const SizedBox(height: AppSpacing.md),
      ToolOutputCard(title: '参数', content: _output),
    ],
  );
}
```

**注册路由与工作台入口**

1. `lib/app/router/route_path.dart`：

```dart
static const String urlParamTool = '/tools/url-param';
```

2. `lib/app/router/app_router.dart` 增加 `GoRoute`。
3. `lib/core/registry/feature_registry.dart`：

```dart
static const String urlParamTool = 'dev.url_param';   // moduleId 必须稳定

FeatureDescriptor(
  moduleId: urlParamTool,
  name: 'URL 参数解析',
  description: '拆解 query 参数',
  iconKey: 'url',
  group: FeatureGroup.development,
  route: RoutePath.urlParamTool,
  sortOrder: 90,
  keywords: <String>['url', '参数', 'query'],
),
```

4. 补测试并更新 `docs/MODULE_INDEX.md`、`docs/modules/TOOLBOX.md`。

> 不需要改工作页：工作页只渲染 `tool_favorites`，用户自行添加。

---

## 2. 新增网络工具

结构同上，但：

- Service 放 `network_tools/{tool}/{tool}_service.dart`，只能用 `dart:io` / 现有
  `NetworkProbeService`，**不要**引入 http 客户端库；
- 必须设置超时，并在页面展示「进行中 / 成功 / 失败」三态；
- `FeatureDescriptor.requiresNetwork = true`；
- 失败信息用 `userMessageOf(error, fallback:)`，不要直接显示原始异常。

---

## 3. 新增业务页面

1. 页面放 `features/{module}/presentation/pages/`；
2. 状态放 `features/{module}/presentation/providers/`（页面级用 `autoDispose`）；
3. 数据访问必须经 Service / Repository，**不得**在页面里 `Database`；
4. 必须处理 loading / empty / error 三态（`core/widgets/app_states.dart`）；
5. `await` 之后使用 `context` 前先 `if (!mounted) return;`；
6. 控制器 / 定时器 / 订阅在 `dispose` 释放；`dispose` 里禁止用 `ref`。

---

## 4. 注册路由

```dart
GoRoute(
  path: RoutePath.xxx,
  name: 'xxx',
  builder: (context, state) => const XxxPage(),
),
```

- 参数只传 ID：`state.pathParameters['id']`，缺失时渲染错误页 + 返回入口；
- 敏感页面包 `SensitiveArea`；
- 修改已有路径必须提供兼容映射（通知跳转、Deep Link、模块 route 都是契约）。

---

## 5. 注册工作台工具

见第 1 节第 3 步。要点：

- `moduleId` 一旦发布不得修改（用户收藏按 moduleId 存储）；
- 图标通过 `iconKey` 映射（`features/workspace/presentation/widgets/feature_icon.dart`）；
- 默认入口由 `WorkspaceShortcutService.ensureInitialized()` 在 `main()` 写入一次，
  用户清空后不重写。

---

## 6. 新增 Provider

```dart
// lib/app/providers/{module}_providers.dart
final Provider<XxxService> xxxServiceProvider = Provider<XxxService>(
  (ref) => XxxService(dao: ref.watch(xxxDaoProvider)),
);
```

- DAO 一律放 `database_providers.dart`；
- 新模块文件要在 `app_providers.dart` 里 `export`；
- 需要释放的资源注册 `ref.onDispose`；
- 不要为同一个服务建第二个 Provider。

---

## 7. 扩展已有 Service

先看 `docs/SERVICE_CATALOG.md` 里该 Service 的「对外接口」：

- 只**新增**方法，不改已有签名语义；
- 涉及多表写入必须在同一事务；
- 通知类副作用放到事务提交之后；
- 补对应测试（`test/{module}_*_test.dart`）。

---

## 8. 何时需要新增数据表

只有满足全部条件才新增：

1. 现有表无法通过新增列表达（不是「看起来更整齐」）；
2. 需要独立的主键生命周期；
3. 已确认备份策略（`BusinessBackupPolicy`）；
4. 有迁移方案与回滚说明。

禁止为了少写几个 join 就拆表，也禁止为了「架构整洁」重建已有业务表。

---

## 9. 新增数据库迁移

```dart
// lib/core/database/migrations/migration_v8.dart
class MigrationV8 {
  MigrationV8._();

  /// v7 -> v8：新增 xxx 表。
  ///
  /// 只新增表与索引，不触碰任何已有数据；所有语句幂等。
  static Future<void> run(Database db) async {
    await db.execute('CREATE TABLE IF NOT EXISTS xxx (...)');
    LoggerUtils.i('数据库已升级到 v8：xxx');
  }
}
```

然后：

1. `AppConstants.databaseVersion = 8`；
2. `MigrationRegistry` 的 `_scripts` 加 `8: MigrationV8.run`，`latestVersion = 8`；
3. `LatestSchema.create` 同步建表；
4. `BusinessBackupPolicy` 归类；
5. 补 `test/database_migration_test.dart` 与 `test/schema_v8_migration_test.dart`。

---

## 10. 扩展 AI 工具

1. 在 `AiToolRegistry` 定义工具名 + JSON Schema（参数必须可校验）；
2. 读类工具直接查库；写类工具必须只生成计划：

```dart
static const String prepareXxx = 'prepare_xxx';
```

3. 计划落到 `ai_task_operations`，用户在卡片确认后由
   `TaskOperationHandler` / `KnowledgeOperationHandler` 执行；
4. 写 handler 时复用 `TaskService` / `KnowledgeDocumentService`，不要写 SQL；
5. 补 `test/ai_operation_guard_test.dart` 类用例（版本快照、幂等、越权拒绝）。

---

## 11. 增加自动化测试

| 场景 | 参考文件 |
| --- | --- |
| 任务业务 | `test/task_service_test.dart` |
| 周期日期计算 | `test/recurrence_service_test.dart` |
| 通知对账 | `test/notification_reconcile_test.dart` |
| AI 出站安全 | `test/ai_outbound_guard_test.dart` |
| OCR 分批隔离 | `test/ocr_batch_isolation_test.dart` |
| 备份恢复 | `test/business_backup_restore_test.dart` |
| 架构边界 | `test/architecture_guard_test.dart` |

数据库用 `test/helpers/test_env.dart`（内存 SQLite + Fake 通知）。

---

## 12. 处理敏感业务

- 页面包 `SensitiveArea`；
- 内容走 `SecureClipboardService`（复制后自动清理）；
- 禁止进入日志、通知、AI 上下文、崩溃信息；
- 单元测试用合成凭证，不用真实数据；
- 改动后必须跑 `test/mfa_*`、`test/ai_outbound_guard_test.dart`、
  `test/logging_safety_test.dart`。
