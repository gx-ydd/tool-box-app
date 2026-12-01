import 'package:sqflite/sqflite.dart';

import '../models/task_action_log.dart';

/// 任务操作日志表访问对象。
class TaskActionLogDao {
  TaskActionLogDao(this._db);

  final Database _db;

  static const String table = 'task_action_logs';

  /// 写入操作日志。
  ///
  /// 传入 [executor] 可复用调用方已开启的事务，保证业务与日志的一致性。
  Future<void> insert(TaskActionLog log, {DatabaseExecutor? executor}) async {
    await (executor ?? _db).insert(table, log.toMap());
  }

  /// 查询某个执行记录的操作轨迹，按时间倒序。
  Future<List<TaskActionLog>> findByInstance(
    String instanceId, {
    int limit = 50,
  }) async {
    final rows = await _db.query(
      table,
      where: 'task_instance_id = ?',
      whereArgs: <Object?>[instanceId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(TaskActionLog.fromMap).toList(growable: false);
  }
}
