import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/asset_import_batch.dart';

/// 识别批次数据访问。
class AssetImportBatchDao {
  AssetImportBatchDao(this._db);

  final Database _db;

  Future<void> insert(
    AssetImportBatch batch, {
    DatabaseExecutor? executor,
  }) async {
    await (executor ?? _db).insert('asset_import_batches', batch.toMap());
  }

  Future<void> updateStatus(
    String id, {
    required String status,
    required int importedCount,
    List<String>? warnings,
    DateTime? now,
  }) async {
    await _db.update(
      'asset_import_batches',
      <String, Object?>{
        'status': status,
        'imported_count': importedCount,
        'warnings': warnings == null || warnings.isEmpty
            ? null
            : warnings.join('\n'),
        'updated_at': DateTimeUtils.toUtcMs(now ?? DateTime.now()),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<AssetImportBatch?> findById(String id) async {
    final rows = await _db.query(
      'asset_import_batches',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : AssetImportBatch.fromMap(rows.first);
  }

  /// 最近若干次识别记录，用于设置页排查识别失败情况。
  Future<List<AssetImportBatch>> recent({int limit = 10}) async {
    final rows = await _db.query(
      'asset_import_batches',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(AssetImportBatch.fromMap).toList(growable: false);
  }
}
