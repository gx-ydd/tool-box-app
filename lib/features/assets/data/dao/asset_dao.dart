import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/asset.dart';
import '../models/asset_task_link.dart';
import '../models/asset_type.dart';

/// 资产表数据访问。
///
/// 所有查询都使用参数绑定；删除一律软删除，保留历史用于续费核对。
class AssetDao {
  AssetDao(this._db);

  final Database _db;

  Future<void> insert(Asset asset, {DatabaseExecutor? executor}) async {
    await (executor ?? _db).insert('assets', asset.toMap());
  }

  Future<void> update(Asset asset, {DatabaseExecutor? executor}) async {
    await (executor ?? _db).update(
      'assets',
      asset.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[asset.id],
    );
  }

  Future<Asset?> findById(String id) async {
    final rows = await _db.query(
      'assets',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : Asset.fromMap(rows.first);
  }

  /// 按去重键查找在册资产（仅存在外部实例 ID 时才有键）。
  Future<Asset?> findByIdentityKey(String identityKey) async {
    final rows = await _db.query(
      'assets',
      where: 'identity_key = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[identityKey],
      limit: 1,
    );
    return rows.isEmpty ? null : Asset.fromMap(rows.first);
  }

  /// 名称 + 公网 IP 相同的候选资产，用于提示「可能是重复资产」。
  ///
  /// 仅作为提醒，不作为自动合并依据。
  Future<List<Asset>> findPossibleDuplicates({
    required String name,
    String? publicIp,
  }) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) return const <Asset>[];
    final rows = await _db.query(
      'assets',
      where:
          'deleted_at IS NULL AND lower(name) = lower(?) '
          'AND ((public_ip IS NULL AND ? IS NULL) OR public_ip = ?)',
      whereArgs: <Object?>[normalizedName, publicIp, publicIp],
    );
    return rows.map(Asset.fromMap).toList(growable: false);
  }

  Future<List<Asset>> findActive({
    AssetType? type,
    String? keyword,
    int limit = 30,
    int offset = 0,
  }) async {
    final where = <String>[
      'deleted_at IS NULL',
      "status = '${AssetStatus.active.wire}'",
    ];
    final args = <Object?>[];

    if (type != null) {
      where.add('asset_type = ?');
      args.add(type.wire);
    }
    final trimmed = keyword?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      where.add(
        '(name LIKE ? OR provider LIKE ? OR external_id LIKE ? '
        'OR public_ip LIKE ? OR region LIKE ?)',
      );
      final like = '%$trimmed%';
      args.addAll(<Object?>[like, like, like, like, like]);
    }

    final rows = await _db.query(
      'assets',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'expires_at IS NULL, expires_at ASC, updated_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Asset.fromMap).toList(growable: false);
  }

  Future<int> countActive({AssetType? type, String? keyword}) async {
    final where = <String>[
      'deleted_at IS NULL',
      "status = '${AssetStatus.active.wire}'",
    ];
    final args = <Object?>[];
    if (type != null) {
      where.add('asset_type = ?');
      args.add(type.wire);
    }
    final trimmed = keyword?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      where.add(
        '(name LIKE ? OR provider LIKE ? OR external_id LIKE ? '
        'OR public_ip LIKE ? OR region LIKE ?)',
      );
      final like = '%$trimmed%';
      args.addAll(<Object?>[like, like, like, like, like]);
    }
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM assets WHERE ${where.join(' AND ')}',
      args,
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 各类型在册数量，用于列表页顶部分类筛选。
  Future<Map<AssetType, int>> countByType() async {
    final rows = await _db.rawQuery(
      'SELECT asset_type, COUNT(*) AS c FROM assets '
      "WHERE deleted_at IS NULL AND status = '${AssetStatus.active.wire}' "
      'GROUP BY asset_type',
    );
    final result = <AssetType, int>{};
    for (final row in rows) {
      final type = AssetType.fromWire(row['asset_type'] as String?);
      result[type] = (row['c'] as int?) ?? 0;
    }
    return result;
  }

  /// 指定天数内到期的在册资产。
  Future<List<Asset>> findExpiringSoon({
    required DateTime now,
    int days = 30,
  }) async {
    final from = DateTimeUtils.toUtcMs(now);
    final to = DateTimeUtils.toUtcMs(now.add(Duration(days: days)));
    final rows = await _db.query(
      'assets',
      where:
          'deleted_at IS NULL '
          "AND status = '${AssetStatus.active.wire}' "
          'AND expires_at IS NOT NULL '
          'AND expires_at >= ? AND expires_at <= ?',
      whereArgs: <Object?>[from, to],
      orderBy: 'expires_at ASC',
    );
    return rows.map(Asset.fromMap).toList(growable: false);
  }

  Future<void> softDelete(String id, DateTime now) async {
    await _db.update(
      'assets',
      <String, Object?>{
        'deleted_at': DateTimeUtils.toUtcMs(now),
        'updated_at': DateTimeUtils.toUtcMs(now),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  // ------------------------------------------------------------- 任务关联

  Future<void> insertLink(
    AssetTaskLink link, {
    DatabaseExecutor? executor,
  }) async {
    await (executor ?? _db).insert('asset_task_links', <String, Object?>{
      'id': link.id,
      'asset_id': link.assetId,
      'task_id': link.taskId,
      'link_type': link.linkType,
      'created_at': DateTimeUtils.toUtcMs(link.createdAt),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<List<AssetTaskLink>> linksOfAsset(String assetId) async {
    final rows = await _db.query(
      'asset_task_links',
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      orderBy: 'created_at DESC',
    );
    return rows
        .map(
          (row) => AssetTaskLink(
            id: row['id'] as String,
            assetId: row['asset_id'] as String,
            taskId: row['task_id'] as String,
            linkType:
                (row['link_type'] as String?) ?? AssetTaskLink.typeRenewal,
            createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
          ),
        )
        .toList(growable: false);
  }

  Future<bool> hasLink(String assetId, String taskId) async {
    final rows = await _db.query(
      'asset_task_links',
      columns: <String>['id'],
      where: 'asset_id = ? AND task_id = ?',
      whereArgs: <Object?>[assetId, taskId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }
}
