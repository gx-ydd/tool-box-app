import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/workspace/domain/tool_preference_service.dart';
import '../../features/workspace/domain/workspace_shortcut_service.dart';
import 'core_providers.dart';
import 'database_providers.dart';

/// 工作台（「我的工具」）装配。
///
/// 工作页只渲染用户添加的入口；默认入口由
/// [WorkspaceShortcutService.ensureInitialized] 在 `main()` 写入一次。
final Provider<ToolPreferenceService> toolPreferenceServiceProvider =
    Provider<ToolPreferenceService>(
      (ref) => ToolPreferenceService(
        ref.watch(appDatabaseProvider).db,
        usageEnabled: () =>
            ref.read(appSettingsServiceProvider).toolUsageStatsEnabled,
      ),
    );

/// 工作页「我的工具」：常用工具、添加/移除、排序与默认入口初始化。
final Provider<WorkspaceShortcutService> workspaceShortcutServiceProvider =
    Provider<WorkspaceShortcutService>(
      (ref) => WorkspaceShortcutService(
        preferences: ref.watch(toolPreferenceServiceProvider),
        settings: ref.watch(appSettingsServiceProvider),
      ),
    );
