import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/registry/feature_descriptor.dart';

/// 工作页业务概览（全部来自 SQLite，保持紧凑，不承载任务列表）。
class WorkspaceOverview {
  const WorkspaceOverview({
    required this.assetTotal,
    required this.assetExpiringSoon,
    required this.overdue,
  });

  /// IT 资产总数。
  final int assetTotal;

  /// 30 天内到期的资产数量。
  final int assetExpiringSoon;

  /// 已逾期的任务数量。
  final int overdue;

  static const WorkspaceOverview empty = WorkspaceOverview(
    assetTotal: 0,
    assetExpiringSoon: 0,
    overdue: 0,
  );
}

final FutureProvider<WorkspaceOverview> workspaceOverviewProvider =
    FutureProvider<WorkspaceOverview>((ref) async {
      final taskRepository = ref.watch(taskRepositoryProvider);
      final stats = await taskRepository.stats();
      final assetRepository = ref.watch(assetRepositoryProvider);
      final assetTotal = await assetRepository.count();
      final expiring = await assetRepository.expiringSoon(days: 30);
      return WorkspaceOverview(
        assetTotal: assetTotal,
        assetExpiringSoon: expiring.length,
        overdue: stats.overdue,
      );
    });

/// 我的工具：工作页唯一展示的工具入口（用户已添加，按自定义顺序）。
final FutureProvider<List<FeatureEntry>> workspaceShortcutsProvider =
    FutureProvider<List<FeatureEntry>>(
      (ref) => ref.watch(workspaceShortcutServiceProvider).shortcuts(),
    );

/// 全部可用工具，供「更多工具」页搜索、分组浏览与添加/移除。
final FutureProvider<List<FeatureEntry>> workspaceCatalogProvider =
    FutureProvider<List<FeatureEntry>>(
      (ref) => ref.watch(workspaceShortcutServiceProvider).catalog(),
    );

/// 入口数量是否已多到需要提示精简。
final FutureProvider<bool> workspaceTrimHintProvider = FutureProvider<bool>(
  (ref) => ref.watch(workspaceShortcutServiceProvider).shouldSuggestTrim(),
);
