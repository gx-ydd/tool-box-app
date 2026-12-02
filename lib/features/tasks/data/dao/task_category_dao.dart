import 'package:sqflite/sqflite.dart';

import '../models/task_category.dart';

/// 任务分类表访问对象。
class TaskCategoryDao {
  TaskCategoryDao(this._db);

  final Database _db;

  static const String table = 'task_categories';

  /// 批量写入（内置分类初始化使用，已存在则跳过）。
  Future<void> insertAll(
    List<TaskCategory> categories, {
    DatabaseExecutor? executor,
  }) async {
    final target = executor ?? _db;
    final batch = target.batch();
    for (final category in categories) {
      batch.insert(
        table,
        category.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> insert(TaskCategory category) async {
    await _db.insert(table, category.toMap());
  }

  Future<void> update(TaskCategory category) async {
    await _db.update(
      table,
      category.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[category.id],
    );
  }

  /// 按排序号返回分类；默认包含已停用分类（管理页需要）。
  Future<List<TaskCategory>> findAll({bool enabledOnly = false}) async {
    final rows = await _db.query(
      table,
      where: enabledOnly ? 'is_enabled = 1' : null,
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(TaskCategory.fromMap).toList(growable: false);
  }

  Future<TaskCategory?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TaskCategory.fromMap(rows.first);
  }

  Future<int> maxSortOrder() async {
    final rows = await _db.rawQuery('SELECT MAX(sort_order) AS m FROM $table');
    return (rows.first['m'] as int?) ?? 0;
  }

  /// 指定分类下未删除任务的数量，用于判断能否物理删除。
  Future<int> usageCount(String categoryId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM tasks '
      'WHERE category_id = ? AND deleted_at IS NULL',
      <Object?>[categoryId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<void> deleteById(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 在事务中批量更新排序号。
  Future<void> updateSortOrders(
    Map<String, int> orders, {
    DatabaseExecutor? executor,
  }) async {
    final target = executor ?? _db;
    final batch = target.batch();
    for (final entry in orders.entries) {
      batch.update(
        table,
        <String, Object?>{'sort_order': entry.value},
        where: 'id = ?',
        whereArgs: <Object?>[entry.key],
      );
    }
    await batch.commit(noResult: true);
  }
}
