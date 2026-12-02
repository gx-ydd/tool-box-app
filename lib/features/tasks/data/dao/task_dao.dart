import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/task_definition.dart';

/// 任务定义表访问对象。
class TaskDao {
  TaskDao(this._db);

  final Database _db;

  static const String table = 'tasks';

  Future<void> insert(TaskDefinition task) async {
    await _db.insert(
      table,
      task.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  /// 在调用方事务内插入任务定义。
  Future<void> insertIn(DatabaseExecutor executor, TaskDefinition task) async {
    await executor.insert(table, task.toMap());
  }

  /// 在调用方事务内更新任务定义。
  Future<void> updateIn(DatabaseExecutor executor, TaskDefinition task) async {
    await executor.update(
      table,
      task.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[task.id],
    );
  }

  Future<void> update(TaskDefinition task) async {
    await _db.update(
      table,
      task.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[task.id],
    );
  }

  Future<TaskDefinition?> findById(
    String id, {
    bool includeDeleted = false,
  }) async {
    final rows = await _db.query(
      table,
      where: includeDeleted ? 'id = ?' : 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TaskDefinition.fromMap(rows.first);
  }

  /// 查询全部未删除的任务定义。
  Future<List<TaskDefinition>> findAll({bool onlyActive = false}) async {
    final rows = await _db.query(
      table,
      where: onlyActive
          ? 'deleted_at IS NULL AND is_active = 1'
          : 'deleted_at IS NULL',
      orderBy: 'created_at DESC',
    );
    return rows.map(TaskDefinition.fromMap).toList(growable: false);
  }

  /// 查询需要生成执行记录的活跃周期任务。
  Future<List<TaskDefinition>> findActiveRecurring() async {
    final rows = await _db.query(
      table,
      where: "deleted_at IS NULL AND is_active = 1 AND repeat_type != 'none'",
    );
    return rows.map(TaskDefinition.fromMap).toList(growable: false);
  }

  /// 查询全部活跃任务（含非周期任务）。
  Future<List<TaskDefinition>> findActive() async {
    final rows = await _db.query(
      table,
      where: 'deleted_at IS NULL AND is_active = 1',
    );
    return rows.map(TaskDefinition.fromMap).toList(growable: false);
  }

  Future<void> updateActive(
    String id,
    bool isActive,
    DateTime updatedAt,
  ) async {
    await _db.update(
      table,
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': DateTimeUtils.toUtcMs(updatedAt),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 软删除：保留任务定义与历史执行记录。
  Future<void> softDelete(String id, DateTime deletedAt) async {
    await _db.update(
      table,
      <String, Object?>{
        'is_active': 0,
        'deleted_at': DateTimeUtils.toUtcMs(deletedAt),
        'updated_at': DateTimeUtils.toUtcMs(deletedAt),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<int> countActive() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table WHERE deleted_at IS NULL AND is_active = 1',
    );
    return (result.first['c'] as int?) ?? 0;
  }

  /// 同一任务链上的全部任务定义（按代数升序）。
  Future<List<TaskDefinition>> findByChain(String chainId) async {
    final rows = await _db.query(
      table,
      where: 'task_chain_id = ?',
      whereArgs: <Object?>[chainId],
      orderBy: 'generation_index ASC, created_at ASC',
    );
    return rows.map(TaskDefinition.fromMap).toList(growable: false);
  }

  /// 由指定任务定义派生的后续任务（未删除）。
  Future<List<TaskDefinition>> findBySource(String sourceTaskId) async {
    final rows = await _db.query(
      table,
      where: 'source_task_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[sourceTaskId],
      orderBy: 'created_at ASC',
    );
    return rows.map(TaskDefinition.fromMap).toList(growable: false);
  }

  /// 指定分类的活跃任务，用于分类管理页展示使用情况。
  Future<int> countByCategory(String categoryId) async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table '
      'WHERE category_id = ? AND deleted_at IS NULL',
      <Object?>[categoryId],
    );
    return (result.first['c'] as int?) ?? 0;
  }
}
