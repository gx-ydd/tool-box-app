/// 资产与运维任务的关联记录。
///
/// 使用独立关联表而不在任务表上加字段：
/// 同一资产可能同时关联「续费提醒」与「巡检」等多个任务，
/// 且任务软删除后关联记录仍可作为历史参考。
class AssetTaskLink {
  const AssetTaskLink({
    required this.id,
    required this.assetId,
    required this.taskId,
    required this.linkType,
    required this.createdAt,
  });

  final String id;
  final String assetId;
  final String taskId;

  /// 关联类型：`renewal`（到期续费/更换提醒）。
  final String linkType;
  final DateTime createdAt;

  static const String typeRenewal = 'renewal';
}
