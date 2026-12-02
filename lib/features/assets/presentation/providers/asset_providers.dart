import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../data/models/asset.dart';
import '../../data/models/asset_type.dart';

/// 资产列表筛选条件。
class AssetFilter {
  const AssetFilter({this.type, this.keyword = ''});

  final AssetType? type;
  final String keyword;

  AssetFilter withType(AssetType? value) =>
      AssetFilter(type: value, keyword: keyword);

  AssetFilter withKeyword(String value) =>
      AssetFilter(type: type, keyword: value);

  @override
  bool operator ==(Object other) =>
      other is AssetFilter && other.type == type && other.keyword == keyword;

  @override
  int get hashCode => Object.hash(type, keyword);
}

/// 资产列表。
///
/// 查询在数据库层完成（类型过滤 + 关键词），
/// 单次最多返回 200 条，超出部分通过关键词收窄，避免一次性构建海量 Widget。
final assetListProvider = FutureProvider.autoDispose
    .family<List<Asset>, AssetFilter>((ref, filter) {
      return ref
          .watch(assetRepositoryProvider)
          .search(type: filter.type, keyword: filter.keyword, limit: 200);
    });

/// 各类型资产数量，用于筛选条展示。
final FutureProvider<Map<AssetType, int>> assetTypeCountsProvider =
    FutureProvider.autoDispose<Map<AssetType, int>>((ref) {
      return ref.watch(assetRepositoryProvider).countsByType();
    });

/// AI 服务是否可用（地址、模型、API Key 均已配置）。
final FutureProvider<bool> aiReadyProvider = FutureProvider.autoDispose<bool>((
  ref,
) {
  return ref.watch(aiConfigRepositoryProvider).isReady();
});

final assetDetailProvider = FutureProvider.autoDispose.family<Asset?, String>(
  (ref, assetId) => ref.watch(assetRepositoryProvider).findById(assetId),
);

/// 资产关联的运维任务（续费提醒等），详情页展示。
final assetLinkedTasksProvider = FutureProvider.autoDispose
    .family<List<TaskDefinition>, String>((ref, assetId) async {
      final assetRepository = ref.watch(assetRepositoryProvider);
      final taskRepository = ref.watch(taskRepositoryProvider);
      final links = await assetRepository.linksOf(assetId);
      final tasks = <TaskDefinition>[];
      for (final link in links) {
        final definition = await taskRepository.findDefinition(link.taskId);
        if (definition != null) tasks.add(definition);
      }
      return tasks;
    });
