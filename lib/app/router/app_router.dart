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
import '../../features/home/presentation/pages/pending_tasks_page.dart';
import '../../features/settings/presentation/pages/category_edit_page.dart';
import '../../features/settings/presentation/pages/category_manage_page.dart';
import '../../features/settings/presentation/pages/notification_health_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/tasks/presentation/pages/all_tasks_page.dart';
import '../../features/tasks/presentation/pages/task_detail_page.dart';
import '../../features/tasks/presentation/pages/task_edit_page.dart';
import '../presentation/main_shell_page.dart';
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
      initialLocation: RoutePath.pending,
      routes: <RouteBase>[
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              MainShellPage(navigationShell: navigationShell),
          branches: <StatefulShellBranch>[
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RoutePath.pending,
                  builder: (context, state) => const PendingTasksPage(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RoutePath.allTasks,
                  builder: (context, state) => const AllTasksPage(),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RoutePath.assistant,
                  builder: (context, state) => const AssistantPage(),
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
