import '../dao/asset_dao.dart';
import '../dao/asset_import_batch_dao.dart';
import '../models/asset.dart';
import '../models/asset_import_batch.dart';
import '../models/asset_task_link.dart';
import '../models/asset_type.dart';

/// 资产仓储：统一资产与识别批次的数据访问入口。
///
/// 业务层（导入服务、任务联动服务）只依赖本类，不直接操作 DAO。
class AssetRepository {
  AssetRepository({
    required AssetDao dao,
    required AssetImportBatchDao batchDao,
  }) : _dao = dao,
       _batchDao = batchDao;

  final AssetDao _dao;
  final AssetImportBatchDao _batchDao;

  Future<List<Asset>> search({
    AssetType? type,
    String? keyword,
    int limit = 30,
    int offset = 0,
  }) {
    return _dao.findActive(
      type: type,
      keyword: keyword,
      limit: limit,
      offset: offset,
    );
  }

  Future<int> count({AssetType? type, String? keyword}) {
    return _dao.countActive(type: type, keyword: keyword);
  }

  Future<Map<AssetType, int>> countsByType() => _dao.countByType();

  Future<List<Asset>> expiringSoon({DateTime? now, int days = 30}) {
    return _dao.findExpiringSoon(now: now ?? DateTime.now(), days: days);
  }

  Future<Asset?> findById(String id) => _dao.findById(id);

  Future<Asset?> findByIdentityKey(String identityKey) {
    return _dao.findByIdentityKey(identityKey);
  }

  Future<List<Asset>> possibleDuplicates({
    required String name,
    String? publicIp,
  }) {
    return _dao.findPossibleDuplicates(name: name, publicIp: publicIp);
  }

  Future<void> save(Asset asset) => _dao.insert(asset);

  Future<void> update(Asset asset) => _dao.update(asset);

  Future<void> archive(String id, {DateTime? now}) {
    return _dao.softDelete(id, now ?? DateTime.now());
  }

  Future<void> createBatch(AssetImportBatch batch) {
    return _batchDao.insert(batch);
  }

  Future<void> finishBatch(
    String id, {
    required String status,
    required int importedCount,
    List<String>? warnings,
  }) {
    return _batchDao.updateStatus(
      id,
      status: status,
      importedCount: importedCount,
      warnings: warnings,
    );
  }

  Future<AssetImportBatch?> findBatch(String id) => _batchDao.findById(id);

  Future<List<AssetImportBatch>> recentBatches({int limit = 10}) {
    return _batchDao.recent(limit: limit);
  }

  Future<List<AssetTaskLink>> linksOf(String assetId) {
    return _dao.linksOfAsset(assetId);
  }

  Future<void> linkTask({
    required String assetId,
    required String taskId,
    String linkType = AssetTaskLink.typeRenewal,
    DateTime? now,
  }) {
    return _dao.insertLink(
      AssetTaskLink(
        id: '$assetId-$taskId',
        assetId: assetId,
        taskId: taskId,
        linkType: linkType,
        createdAt: now ?? DateTime.now(),
      ),
    );
  }

  Future<bool> hasLink(String assetId, String taskId) {
    return _dao.hasLink(assetId, taskId);
  }
}
