import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/image_source_service.dart';
import '../../features/ai_assistant/presentation/pages/ai_settings_page.dart';
import '../../features/ai_assistant/presentation/pages/assistant_page.dart';
import '../../features/assets/presentation/pages/asset_detail_page.dart';
import '../../features/assets/presentation/pages/asset_list_page.dart';
import '../../features/assets/presentation/pages/asset_review_page.dart';
import '../../features/assets/presentation/pages/asset_scan_page.dart';
import '../../features/authenticator/presentation/pages/mfa_add_page.dart';
import '../../features/authenticator/presentation/pages/mfa_backup_page.dart';
import '../../features/authenticator/presentation/pages/mfa_categories_page.dart';
import '../../features/authenticator/presentation/pages/mfa_edit_page.dart';
import '../../features/authenticator/presentation/pages/mfa_list_page.dart';
import '../../core/security/sensitive_area.dart';
import '../../features/backup/presentation/pages/backup_page.dart';
import '../../features/home/presentation/pages/pending_tasks_page.dart';
import '../../features/knowledge_base/data/models/knowledge_query.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_categories_browse_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_category_detail_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_category_manage_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_detail_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_drafts_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_edit_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_home_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_list_page.dart';
import '../../features/knowledge_base/presentation/pages/knowledge_versions_page.dart';
import '../../features/settings/presentation/pages/category_edit_page.dart';
import '../../features/settings/presentation/pages/category_manage_page.dart';
import '../../features/settings/presentation/pages/notification_health_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/ssl_checker/presentation/pages/ssl_check_page.dart';
import '../../features/tasks/presentation/pages/all_tasks_page.dart';
import '../../features/tasks/presentation/pages/operations_calendar_page.dart';
import '../../features/tasks/presentation/pages/task_detail_page.dart';
import '../../features/tasks/presentation/pages/task_edit_page.dart';
import '../../features/toolbox/presentation/pages/dev_tools_pages.dart';
import '../../features/toolbox/presentation/pages/network_tools_pages.dart';
import '../../features/toolbox/presentation/pages/security_tools_pages.dart';
import '../../features/workspace/presentation/pages/more_tools_page.dart';
import '../../features/workspace/presentation/pages/workspace_page.dart';
import '../presentation/main_shell_page.dart';
import 'app_tab.dart';
import 'route_path.dart';

/// 应用路由配置。
class AppRouter {
  AppRouter._();

  /// 根导航器 Key，用于全局页面的导航与提示。
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'rootNavigator');

  static GoRouter create() {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      // 默认启动进入「待办」（V3.3.0）。
      initialLocation: AppTabId.defaultTab.location,
      routes: <RouteBase>[
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              MainShellPage(navigationShell: navigationShell),
          branches: <StatefulShellBranch>[
            // Tab 1：待办
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: AppTabId.tasks.location,
                  builder: (context, state) => const PendingTasksPage(),
                ),
              ],
            ),
            // Tab 2：工作
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: AppTabId.workspace.location,
                  builder: (context, state) => const WorkspacePage(),
                  routes: <RouteBase>[
                    GoRoute(
                      path: 'tools',
                      parentNavigatorKey: rootNavigatorKey,
                      builder: (context, state) => const MoreToolsPage(),
                    ),
                  ],
                ),
              ],
            ),
            // Tab 3：知识库
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: AppTabId.knowledge.location,
                  builder: (context, state) => const KnowledgeHomePage(),
                ),
              ],
            ),
          ],
        ),
        GoRoute(
          path: RoutePath.taskNew,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const TaskEditPage(),
        ),
        GoRoute(
          path: '/task/:id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) {
            return TaskDetailPage(
              instanceId: state.pathParameters['id'] ?? '',
              autoSnooze: state.uri.queryParameters['snooze'] == '1',
            );
          },
          routes: <RouteBase>[
            GoRoute(
              path: 'edit',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) =>
                  TaskEditPage(taskId: state.pathParameters['id']),
            ),
          ],
        ),
        GoRoute(
          path: RoutePath.allTasks,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const AllTasksPage(),
        ),
        GoRoute(
          path: RoutePath.calendar,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const OperationsCalendarPage(),
        ),
        GoRoute(
          path: RoutePath.assistant,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const AssistantPage(),
        ),
        GoRoute(
          path: RoutePath.settings,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SettingsPage(),
        ),
        GoRoute(
          path: RoutePath.assets,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const AssetListPage(),
          routes: <RouteBase>[
            GoRoute(
              path: 'import',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => AssetScanPage(
                initialSource: _parseSource(
                  state.uri.queryParameters['source'],
                ),
              ),
            ),
            GoRoute(
              path: 'review',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => const AssetReviewPage(),
            ),
            GoRoute(
              path: ':id',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) =>
                  AssetDetailPage(assetId: state.pathParameters['id'] ?? ''),
            ),
          ],
        ),
        GoRoute(
          path: RoutePath.aiSettings,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const AiSettingsPage(),
        ),
        GoRoute(
          path: RoutePath.notificationHealth,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const NotificationHealthPage(),
        ),
        GoRoute(
          path: RoutePath.categories,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const CategoryManagePage(),
        ),
        GoRoute(
          path: RoutePath.categoryNew,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const CategoryEditPage(),
        ),
        GoRoute(
          path: '/settings/categories/:id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              CategoryEditPage(categoryId: state.pathParameters['id']),
        ),
        GoRoute(
          path: RoutePath.backup,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SensitiveArea(child: BackupPage()),
        ),
        // ---------------------------------------------------- 知识库
        GoRoute(
          path: RoutePath.knowledgeList,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return KnowledgeListPage(
              categoryId: params['category'],
              scope: knowledgeScopeFromWire(params['scope']),
              keyword: params['q'] ?? '',
            );
          },
        ),
        GoRoute(
          path: RoutePath.knowledgeSearch,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              KnowledgeListPage(keyword: state.uri.queryParameters['q'] ?? ''),
        ),
        GoRoute(
          path: RoutePath.knowledgeNew,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => KnowledgeEditPage(
            initialCategoryId: state.uri.queryParameters['category'],
            draftId: state.uri.queryParameters['draft'],
          ),
        ),
        GoRoute(
          path: RoutePath.knowledgeCategories,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const KnowledgeCategoryManagePage(),
        ),
        GoRoute(
          path: RoutePath.knowledgeDrafts,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const KnowledgeDraftsPage(),
        ),
        GoRoute(
          path: RoutePath.knowledgeCategoriesBrowse,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const KnowledgeCategoriesBrowsePage(),
        ),
        GoRoute(
          path: '/knowledge/category/:id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => KnowledgeCategoryDetailPage(
            categoryId: state.pathParameters['id'] ?? '',
          ),
        ),
        GoRoute(
          path: '/knowledge/doc/:id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              KnowledgeDetailPage(documentId: state.pathParameters['id'] ?? ''),
          routes: <RouteBase>[
            GoRoute(
              path: 'edit',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) =>
                  KnowledgeEditPage(documentId: state.pathParameters['id']),
            ),
            GoRoute(
              path: 'versions',
              parentNavigatorKey: rootNavigatorKey,
              builder: (context, state) => KnowledgeVersionsPage(
                documentId: state.pathParameters['id'] ?? '',
              ),
            ),
          ],
        ),
        // ---------------------------------------------------- MFA
        GoRoute(
          path: RoutePath.mfa,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              const SensitiveArea(child: MfaListPage()),
        ),
        GoRoute(
          path: RoutePath.mfaAdd,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SensitiveArea(child: MfaAddPage()),
        ),
        GoRoute(
          path: '/mfa/account/:id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => SensitiveArea(
            child: MfaEditPage(accountId: state.pathParameters['id'] ?? ''),
          ),
        ),
        GoRoute(
          path: RoutePath.mfaCategories,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              const SensitiveArea(child: MfaCategoriesPage()),
        ),
        GoRoute(
          path: RoutePath.mfaBackup,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              const SensitiveArea(child: MfaBackupPage()),
        ),
        // ---------------------------------------------------- 安全工具
        GoRoute(
          path: RoutePath.passwordGenerator,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) =>
              const SensitiveArea(child: PasswordGeneratorPage()),
        ),
        GoRoute(
          path: RoutePath.hashTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const HashToolPage(),
        ),
        GoRoute(
          path: RoutePath.qrTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const QrToolPage(),
        ),
        // ---------------------------------------------------- 网络工具
        GoRoute(
          path: RoutePath.sslTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SslCheckPage(),
        ),
        GoRoute(
          path: RoutePath.dnsTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const DnsToolPage(),
        ),
        GoRoute(
          path: RoutePath.tcpTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const TcpProbePage(),
        ),
        GoRoute(
          path: RoutePath.httpTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const HttpProbePage(),
        ),
        GoRoute(
          path: RoutePath.subnetTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const SubnetToolPage(),
        ),
        // ---------------------------------------------------- 开发工具
        GoRoute(
          path: RoutePath.jsonTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const JsonToolPage(),
        ),
        GoRoute(
          path: RoutePath.base64Tool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const Base64ToolPage(),
        ),
        GoRoute(
          path: RoutePath.urlTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const UrlToolPage(),
        ),
        GoRoute(
          path: RoutePath.uuidTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const UuidToolPage(),
        ),
        GoRoute(
          path: RoutePath.timestampTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const TimestampToolPage(),
        ),
        GoRoute(
          path: RoutePath.cronTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const CronToolPage(),
        ),
        GoRoute(
          path: RoutePath.jwtTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const JwtToolPage(),
        ),
        GoRoute(
          path: RoutePath.regexTool,
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) => const RegexToolPage(),
        ),
      ],
      errorBuilder: (context, state) => Scaffold(
        appBar: AppBar(title: const Text('页面不存在')),
        body: Center(child: Text('未找到路径：${state.uri}')),
      ),
    );
  }
}

/// 解析识别入口的图片来源参数，缺省为相册。
AssetImageSource? _parseSource(String? value) {
  if (value == null) return null;
  return value == 'camera' ? AssetImageSource.camera : AssetImageSource.gallery;
}

/// 全局路由实例。
final Provider<GoRouter> routerProvider = Provider<GoRouter>(
  (ref) => AppRouter.create(),
);
