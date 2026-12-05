import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/registry/feature_descriptor.dart';

/// 工作台运维概览数据（全部来自 SQLite）。
class WorkspaceOverview {
  const WorkspaceOverview({
    required this.pendingToday,
    required this.overdue,
    required this.totalOpen,
    required this.assetTotal,
    required this.assetExpiringSoon,
  });

  final int pendingToday;
  final int overdue;
  final int totalOpen;
  final int assetTotal;
  final int assetExpiringSoon;

  static const WorkspaceOverview empty = WorkspaceOverview(
    pendingToday: 0,
    overdue: 0,
    totalOpen: 0,
    assetTotal: 0,
    assetExpiringSoon: 0,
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
        pendingToday: stats.pendingToday,
        overdue: stats.overdue,
        totalOpen: stats.totalOpen,
        assetTotal: assetTotal,
        assetExpiringSoon: expiring.length,
      );
    });

/// 收藏功能（按用户排序）。
final FutureProvider<List<FeatureEntry>> workspaceFavoritesProvider =
    FutureProvider<List<FeatureEntry>>(
      (ref) => ref.watch(toolPreferenceServiceProvider).favorites(),
    );

/// 最近使用的工具。
final FutureProvider<List<FeatureEntry>> workspaceRecentProvider =
    FutureProvider<List<FeatureEntry>>(
      (ref) => ref.watch(toolPreferenceServiceProvider).recent(),
    );

/// 按分组划分的功能宫格。
final FutureProvider<Map<FeatureGroup, List<FeatureEntry>>>
workspaceGroupsProvider = FutureProvider<Map<FeatureGroup, List<FeatureEntry>>>(
  (ref) => ref.watch(toolPreferenceServiceProvider).grouped(),
);

/// 全局功能搜索。
final FutureProvider<List<FeatureEntry>> workspaceEntriesProvider =
    FutureProvider<List<FeatureEntry>>(
      (ref) => ref.watch(toolPreferenceServiceProvider).entries(),
    );
