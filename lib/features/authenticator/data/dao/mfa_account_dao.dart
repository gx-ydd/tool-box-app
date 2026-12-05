import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/mfa_account.dart';
import '../models/mfa_category.dart';

/// MFA 账号元数据访问对象。
///
/// 注意：表中不包含任何密钥、验证码字段，密钥只存在于平台安全存储。
class MfaAccountDao {
  MfaAccountDao(this._db);

  final Database _db;

  static const String table = 'mfa_accounts';

  Future<List<MfaAccount>> listAll() async {
    final rows = await _db.query(
      table,
      orderBy: 'is_favorite DESC, sort_order ASC, created_at ASC',
    );
    return rows.map(MfaAccount.fromMap).toList(growable: false);
  }

  Future<List<MfaAccount>> listByCategory(String categoryId) async {
    final rows = await _db.query(
      table,
      where: 'category_id = ?',
      whereArgs: <Object?>[categoryId],
      orderBy: 'is_favorite DESC, sort_order ASC, created_at ASC',
    );
    return rows.map(MfaAccount.fromMap).toList(growable: false);
  }

  Future<List<MfaAccount>> listByAsset(String assetId) async {
    final rows = await _db.rawQuery(
      '''
      SELECT a.* FROM $table a
      JOIN asset_mfa_relations r ON r.mfa_account_id = a.id
      WHERE r.asset_id = ?
      ORDER BY a.sort_order ASC, a.created_at ASC
    ''',
      <Object?>[assetId],
    );
    return rows.map(MfaAccount.fromMap).toList(growable: false);
  }

  Future<MfaAccount?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MfaAccount.fromMap(rows.first);
  }

  /// 按服务商/账号名搜索（仅元数据，不涉及密钥）。
  Future<List<MfaAccount>> search(String keyword) async {
    final query = keyword.trim();
    if (query.isEmpty) return listAll();
    final like = '%${_escapeLike(query)}%';
    final rows = await _db.query(
      table,
      where:
          "issuer LIKE ? ESCAPE '\\' OR account_name LIKE ? ESCAPE '\\' "
          "OR display_name LIKE ? ESCAPE '\\'",
      whereArgs: <Object?>[like, like, like],
      orderBy: 'is_favorite DESC, sort_order ASC',
    );
    return rows.map(MfaAccount.fromMap).toList(growable: false);
  }

  Future<void> insert(MfaAccount account) async {
    await _db.insert(table, account.toMap());
  }

  Future<void> update(MfaAccount account) async {
    await _db.update(
      table,
      account.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[account.id],
    );
  }

  Future<void> updateStorageStatus(String id, MfaStorageStatus status) async {
    await _db.update(
      table,
      <String, Object?>{
        'storage_status': status.wire,
        'updated_at': DateTimeUtils.toUtcMs(DateTime.now()),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> markUsed(String id) async {
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    await _db.update(
      table,
      <String, Object?>{'last_used_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<int> countAll() async {
    final result = await _db.rawQuery('SELECT COUNT(*) AS c FROM $table');
    return (result.first['c'] as int?) ?? 0;
  }

  Future<int> nextSortOrder() async {
    final result = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $table',
    );
    return (result.first['n'] as int?) ?? 0;
  }

  Future<void> reorder(List<String> orderedIds) async {
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    final batch = _db.batch();
    for (var i = 0; i < orderedIds.length; i++) {
      batch.update(
        table,
        <String, Object?>{'sort_order': i, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[orderedIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 启动自检：列出状态异常（非 active）的账号。
  Future<List<MfaAccount>> listUnhealthy() async {
    final rows = await _db.query(
      table,
      where: "storage_status <> 'active'",
      orderBy: 'updated_at ASC',
    );
    return rows.map(MfaAccount.fromMap).toList(growable: false);
  }

  static String _escapeLike(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
