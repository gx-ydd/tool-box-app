import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../models/asset_mfa_relation.dart';

/// 资产与 MFA 账号关联访问对象。
class AssetMfaRelationDao {
  AssetMfaRelationDao(this._db);

  final Database _db;

  static const String table = 'asset_mfa_relations';

  Future<List<AssetMfaRelation>> listByAccount(String accountId) async {
    final rows = await _db.query(
      table,
      where: 'mfa_account_id = ?',
      whereArgs: <Object?>[accountId],
      orderBy: 'created_at ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<List<AssetMfaRelation>> listByAsset(String assetId) async {
    final rows = await _db.query(
      table,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      orderBy: 'created_at ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  /// 新增关联；已存在时仅更新关联类型与说明（唯一约束保证不重复）。
  Future<void> upsert({
    required String assetId,
    required String mfaAccountId,
    AssetMfaRelationType relationType = AssetMfaRelationType.login,
    String? description,
  }) async {
    final now = DateTime.now();
    final existing = await _db.query(
      table,
      where: 'asset_id = ? AND mfa_account_id = ?',
      whereArgs: <Object?>[assetId, mfaAccountId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await _db.update(
        table,
        <String, Object?>{
          'relation_type': relationType.wire,
          'description': description,
          'updated_at': DateTimeUtils.toUtcMs(now),
        },
        where: 'asset_id = ? AND mfa_account_id = ?',
        whereArgs: <Object?>[assetId, mfaAccountId],
      );
      return;
    }
    await _db.insert(table, <String, Object?>{
      'id': IdUtils.next(),
      'asset_id': assetId,
      'mfa_account_id': mfaAccountId,
      'relation_type': relationType.wire,
      'description': description,
      'created_at': DateTimeUtils.toUtcMs(now),
      'updated_at': DateTimeUtils.toUtcMs(now),
    });
  }

  Future<void> deleteRelation({
    required String assetId,
    required String mfaAccountId,
  }) async {
    await _db.delete(
      table,
      where: 'asset_id = ? AND mfa_account_id = ?',
      whereArgs: <Object?>[assetId, mfaAccountId],
    );
  }

  /// 删除账号前清理关联关系（不级联删除账号本身）。
  Future<void> deleteByAccount(String accountId) async {
    await _db.delete(
      table,
      where: 'mfa_account_id = ?',
      whereArgs: <Object?>[accountId],
    );
  }

  AssetMfaRelation _fromRow(Map<String, Object?> row) => AssetMfaRelation(
    id: row['id'] as String,
    assetId: row['asset_id'] as String,
    mfaAccountId: row['mfa_account_id'] as String,
    relationType: AssetMfaRelationType.fromWire(
      row['relation_type'] as String?,
    ),
    description: row['description'] as String?,
    createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
    updatedAt: DateTimeUtils.fromUtcMs(row['updated_at'] as int),
  );
}
