import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/mfa_category.dart';

/// MFA 分类访问对象。
class MfaCategoryDao {
  MfaCategoryDao(this._db);

  final Database _db;

  static const String table = 'mfa_categories';

  Future<List<MfaCategory>> listAll({bool onlyEnabled = false}) async {
    final rows = await _db.query(
      table,
      where: onlyEnabled ? 'is_enabled = 1' : null,
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<MfaCategory?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<MfaCategory?> findByNormalizedName(String normalizedName) async {
    final rows = await _db.query(
      table,
      where: 'normalized_name = ?',
      whereArgs: <Object?>[normalizedName],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<void> insert(MfaCategory category) async {
    await _db.insert(table, _toRow(category));
  }

  Future<void> update(MfaCategory category) async {
    await _db.update(
      table,
      _toRow(category),
      where: 'id = ?',
      whereArgs: <Object?>[category.id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 统计分类下的账号数量，删除前必须检查。
  Future<int> countAccounts(String categoryId) async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM mfa_accounts WHERE category_id = ?',
      <Object?>[categoryId],
    );
    return (result.first['c'] as int?) ?? 0;
  }

  Future<int> nextSortOrder() async {
    final result = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $table',
    );
    return (result.first['n'] as int?) ?? 0;
  }

  /// 批量重排：按传入顺序写入 sort_order。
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

  Map<String, Object?> _toRow(MfaCategory category) => <String, Object?>{
    'id': category.id,
    'name': category.name,
    'normalized_name': category.normalizedName,
    'description': category.description,
    'icon_key': category.iconKey,
    'color': category.color,
    'sort_order': category.sortOrder,
    'is_system': category.isSystem ? 1 : 0,
    'is_enabled': category.isEnabled ? 1 : 0,
    'created_at': DateTimeUtils.toUtcMs(category.createdAt),
    'updated_at': DateTimeUtils.toUtcMs(category.updatedAt),
  };

  MfaCategory _fromRow(Map<String, Object?> row) => MfaCategory(
    id: row['id'] as String,
    name: (row['name'] as String?) ?? '',
    normalizedName: (row['normalized_name'] as String?) ?? '',
    description: row['description'] as String?,
    iconKey: row['icon_key'] as String?,
    color: row['color'] as String?,
    sortOrder: (row['sort_order'] as int?) ?? 0,
    isSystem: (row['is_system'] as int? ?? 0) == 1,
    isEnabled: (row['is_enabled'] as int? ?? 1) == 1,
    createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
    updatedAt: DateTimeUtils.fromUtcMs(row['updated_at'] as int),
  );
}
