import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/repeat_type.dart';
import '../models/task_instance.dart';
import '../models/task_query.dart';

/// 任务执行记录表访问对象。
///
/// 所有查询都通过参数绑定拼接 SQL，避免注入风险；
/// 分页在数据库层完成，禁止一次性加载全部数据。
class TaskInstanceDao {
  TaskInstanceDao(this._db);

  final Database _db;

  static const String table = 'task_instances';

  /// 统一的基础查询，关联任务定义以补充重复类型。
  ///
  /// 只返回「任务定义未被软删除」的记录：删除任务是软删除（写 `deleted_at`），
  /// 若不过滤，已删除任务的执行记录仍会出现在全部任务、搜索与统计里，
  /// 表现为「删除成功但列表里还在」。
  static const String _baseSelect = '''
SELECT i.*, t.repeat_type AS repeat_type
FROM task_instances i
INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
''';

  /// 不排除软删除任务的基础查询，仅用于按任务 ID 回溯历史。
  static const String _baseSelectWithDeleted = '''
SELECT i.*, t.repeat_type AS repeat_type
FROM task_instances i
INNER JOIN tasks t ON t.id = i.task_id
''';

  /// 「仍未处理」的公共条件，避免各处重复书写状态枚举。
  static const String _openStatusClause =
      'i.status IN (\'pending\',\'snoozed\')';

  Future<void> insert(TaskInstance instance) async {
    await _db.insert(
      table,
      instance.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// 插入执行记录，若 `task_id + scheduled_at` 已存在则返回 `false`。
  Future<bool> insertIfAbsent(TaskInstance instance) async {
    final id = await _db.insert(
      table,
      instance.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return id > 0;
  }

  Future<void> update(TaskInstance instance) async {
    await _db.update(
      table,
      instance.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[instance.id],
    );
  }

  /// 在调用方事务内插入执行记录。
  Future<void> insertIn(
    DatabaseExecutor executor,
    TaskInstance instance,
  ) async {
    await executor.insert(
      table,
      instance.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// 在调用方事务内更新执行记录。
  Future<void> updateIn(
    DatabaseExecutor executor,
    TaskInstance instance,
  ) async {
    await executor.update(
      table,
      instance.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[instance.id],
    );
  }

  /// 更新通知调度元数据。
  ///
  /// 只写通知相关列，**不修改 `updated_at`**：
  /// 通知对账属于后台校准，不应触发业务层的并发修改检测。
  Future<void> updateNotificationStatus(
    String id, {
    required NotificationStatus status,
    required int? notificationId,
    required DateTime? scheduledAt,
    required String? error,
    required int retryCount,
    required DateTime checkedAt,
  }) async {
    await _db.update(
      table,
      <String, Object?>{
        'notification_id': notificationId,
        'notification_status': status.wire,
        'notification_scheduled_at': scheduledAt == null
            ? null
            : DateTimeUtils.toUtcMs(scheduledAt),
        'notification_error': error,
        'notification_retry_count': retryCount,
        'notification_last_checked_at': DateTimeUtils.toUtcMs(checkedAt),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 按通知状态统计未处理记录，用于健康检查页。
  Future<Map<NotificationStatus, int>> countByNotificationStatus() async {
    final rows = await _db.rawQuery(
      'SELECT i.notification_status AS status, COUNT(*) AS c '
      'FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      "WHERE i.status IN ('pending','snoozed') GROUP BY i.notification_status",
    );
    final result = <NotificationStatus, int>{};
    for (final row in rows) {
      final status = NotificationStatus.fromWire(row['status'] as String?);
      result[status] = (row['c'] as int?) ?? 0;
    }
    return result;
  }

  /// 最近调度失败的记录，按检查时间倒序。
  Future<List<TaskInstance>> findNotificationFailures({int limit = 20}) async {
    final rows = await _db.rawQuery(
      '$_baseSelect WHERE i.notification_status = ? '
      'ORDER BY i.notification_last_checked_at DESC LIMIT ?',
      <Object?>[NotificationStatus.failed.wire, limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 下一次计划提醒时间（仅未处理且晚于 [after] 的记录）。
  Future<DateTime?> nextOpenReminderAt({DateTime? after}) async {
    final rows = await _db.rawQuery(
      'SELECT MIN(i.reminder_at) AS next_at FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      "WHERE i.status IN ('pending','snoozed') AND i.reminder_at > ?",
      <Object?>[DateTimeUtils.toUtcMs(after ?? DateTime.now())],
    );
    final value = rows.first['next_at'] as int?;
    return value == null ? null : DateTimeUtils.fromUtcMs(value);
  }

  /// 未来需要提醒的未处理记录数量。
  Future<int> countOpenFuture({DateTime? after}) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      "WHERE i.status IN ('pending','snoozed') AND i.reminder_at > ?",
      <Object?>[DateTimeUtils.toUtcMs(after ?? DateTime.now())],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<TaskInstance?> findById(String id) async {
    final rows = await _db.rawQuery(
      '$_baseSelect WHERE i.id = ? LIMIT 1',
      <Object?>[id],
    );
    if (rows.isEmpty) return null;
    return TaskInstance.fromMap(rows.first);
  }

  Future<TaskInstance?> findByTaskAndScheduled(
    String taskId,
    DateTime scheduledAt,
  ) async {
    final rows = await _db.rawQuery(
      '$_baseSelectWithDeleted WHERE i.task_id = ? AND i.scheduled_at = ? LIMIT 1',
      <Object?>[taskId, DateTimeUtils.toUtcMs(scheduledAt)],
    );
    if (rows.isEmpty) return null;
    return TaskInstance.fromMap(rows.first);
  }

  /// 任务最近一条执行记录（按计划时间倒序）。
  Future<TaskInstance?> findLatestByTask(String taskId) async {
    final rows = await _db.rawQuery(
      '$_baseSelectWithDeleted WHERE i.task_id = ? '
      'ORDER BY i.scheduled_at DESC LIMIT 1',
      <Object?>[taskId],
    );
    if (rows.isEmpty) return null;
    return TaskInstance.fromMap(rows.first);
  }

  Future<List<TaskInstance>> findByTask(
    String taskId, {
    int limit = 100,
  }) async {
    final rows = await _db.rawQuery(
      '$_baseSelectWithDeleted WHERE i.task_id = ? '
      'ORDER BY i.scheduled_at DESC LIMIT ?',
      <Object?>[taskId, limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 全部未处理的执行记录，按提醒时间升序（逾期在前）。
  ///
  /// [limit] 用于待处理列表的分页加载，默认值足以覆盖常见使用场景。
  Future<List<TaskInstance>> findOpen({int limit = 500}) async {
    final rows = await _db.rawQuery(
      "$_baseSelect WHERE i.status IN ('pending','snoozed') "
      'ORDER BY i.reminder_at ASC LIMIT ?',
      <Object?>[limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 用于通知调度的候选记录：未处理且提醒时间在 [from] 之后。
  Future<List<TaskInstance>> findPendingNotifications({
    required DateTime from,
    required int limit,
  }) async {
    final rows = await _db.rawQuery(
      "$_baseSelect WHERE i.status IN ('pending','snoozed') AND i.reminder_at > ? "
      'ORDER BY i.reminder_at ASC LIMIT ?',
      <Object?>[DateTimeUtils.toUtcMs(from), limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 按执行记录 ID 精确查询**仍然有效**的未处理记录（键为记录 ID）。
  ///
  /// 通知对账必须用它判断「系统里的通知是否还有对应任务」：
  /// 用 `findOpen(limit: N)` 的结果做包含判断，会把排在 N 条之后的
  /// 有效任务误判成残留并取消通知（R10）。
  /// 这里的查询条件是主键 IN，不受总条数影响；已软删除任务
  /// （`t.deleted_at` 非空）与已结束记录不会被返回。
  Future<Map<String, TaskInstance>> findOpenByIds(Iterable<String> ids) async {
    final unique = ids.toSet().toList(growable: false);
    if (unique.isEmpty) return const <String, TaskInstance>{};
    final result = <String, TaskInstance>{};
    // SQLite 变量上限通常为 999，分批绑定避免超限。
    const chunkSize = 500;
    for (var start = 0; start < unique.length; start += chunkSize) {
      final end = start + chunkSize > unique.length
          ? unique.length
          : start + chunkSize;
      final chunk = unique.sublist(start, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _db.rawQuery(
        '$_baseSelect WHERE i.id IN ($placeholders) AND $_openStatusClause',
        chunk,
      );
      for (final row in rows) {
        final instance = TaskInstance.fromMap(row);
        result[instance.id] = instance;
      }
    }
    return result;
  }

  /// 提醒时间已过、但仍挂着通知或处于调度失败状态的未处理记录。
  ///
  /// 对账需要把它们标记为 `expired` 并取消系统通知。
  /// 与 `findOpen` 不同，这里**不按条数截断**：只筛选真正有通知痕迹的行，
  /// 因此不会因为未处理任务超过 1000 条而漏掉该清理的记录。
  Future<List<TaskInstance>> findOverdueWithNotification({
    required DateTime now,
    int limit = 2000,
  }) async {
    final rows = await _db.rawQuery(
      '$_baseSelect WHERE $_openStatusClause '
      'AND i.reminder_at <= ? '
      'AND (i.notification_id IS NOT NULL '
      'OR i.notification_status IN (\'scheduled\',\'deferred\',\'failed\')) '
      'ORDER BY i.reminder_at ASC LIMIT ?',
      <Object?>[DateTimeUtils.toUtcMs(now), limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 指定时间区间内的执行记录（含边界）。
  Future<List<TaskInstance>> findBetween(
    DateTime from,
    DateTime to, {
    Set<TaskStatus> statuses = const <TaskStatus>{},
    int limit = 200,
  }) async {
    final clause = _buildWhere(statuses: statuses, from: from, to: to);
    final rows = await _db.rawQuery(
      '$_baseSelect ${clause.sql} ORDER BY i.scheduled_at ASC LIMIT ?',
      <Object?>[...clause.args, limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 关键词搜索（标题或描述快照）。
  Future<List<TaskInstance>> searchByKeyword(
    String keyword, {
    int limit = 50,
  }) async {
    final pattern = _likePattern(keyword);
    final rows = await _db.rawQuery(
      "$_baseSelect WHERE (i.title_snapshot LIKE ? ESCAPE '\\' "
      "OR IFNULL(i.description_snapshot, '') LIKE ? ESCAPE '\\') "
      'ORDER BY i.scheduled_at DESC LIMIT ?',
      <Object?>[pattern, pattern, limit],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 分页查询，返回当前页数据。
  Future<List<TaskInstance>> queryPage(TaskQuery query) async {
    final clause = _buildWhere(
      keyword: query.keyword,
      statuses: query.statuses,
      categoryIds: query.categoryIds,
      from: query.from,
      to: query.to,
      repeatType: query.repeatType,
    );
    final rows = await _db.rawQuery(
      '$_baseSelect ${clause.sql} ORDER BY ${_orderBy(query.sort)} LIMIT ? OFFSET ?',
      <Object?>[...clause.args, query.limit, query.offset],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 统计满足条件的数据总量，用于分页与"没有更多"判断。
  Future<int> countQuery(TaskQuery query) async {
    final clause = _buildWhere(
      keyword: query.keyword,
      statuses: query.statuses,
      categoryIds: query.categoryIds,
      from: query.from,
      to: query.to,
      repeatType: query.repeatType,
    );
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      '${clause.sql}',
      clause.args,
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 首页概览统计。
  Future<TaskStats> stats({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final start = DateTimeUtils.toUtcMs(DateTimeUtils.startOfDay(current));
    final end = DateTimeUtils.toUtcMs(DateTimeUtils.endOfDay(current));
    final nowMs = DateTimeUtils.toUtcMs(current);

    final rows = await _db.rawQuery(
      '''
SELECT
  (SELECT COUNT(*) FROM task_instances i
     INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
     WHERE i.status IN ('pending','snoozed')
       AND i.reminder_at BETWEEN ? AND ?) AS pending_today,
  (SELECT COUNT(*) FROM task_instances i
     INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
     WHERE i.status IN ('pending','snoozed') AND i.reminder_at < ?) AS overdue,
  (SELECT COUNT(*) FROM task_instances i
     INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
     WHERE i.status = 'completed' AND i.completed_at BETWEEN ? AND ?) AS completed_today,
  (SELECT COUNT(*) FROM task_instances i
     INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
     WHERE i.status IN ('pending','snoozed')) AS total_open
''',
      <Object?>[start, end, nowMs, start, end],
    );
    final row = rows.first;
    return TaskStats(
      pendingToday: (row['pending_today'] as int?) ?? 0,
      overdue: (row['overdue'] as int?) ?? 0,
      completedToday: (row['completed_today'] as int?) ?? 0,
      totalOpen: (row['total_open'] as int?) ?? 0,
    );
  }

  /// 全部未处理记录数量，用于分页判断与概览。
  Future<int> countOpen() async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      "WHERE i.status IN ('pending','snoozed')",
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 按本地自然日统计未处理任务数量（键为 yyyy-MM-dd）。
  ///
  /// 使用 SQLite `localtime` 转换，与列表分组使用同一设备时区；
  /// 用于保证分组头部的数量来自统计结果而非当前已加载数据。
  Future<Map<String, int>> countOpenByDay() async {
    final rows = await _db.rawQuery('''
SELECT strftime('%Y-%m-%d', i.reminder_at / 1000, 'unixepoch', 'localtime') AS day,
       COUNT(*) AS c
FROM task_instances i
INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL
WHERE i.status IN ('pending','snoozed')
GROUP BY day
''');
    return <String, int>{
      for (final row in rows)
        if (row['day'] != null) row['day'] as String: (row['c'] as int?) ?? 0,
    };
  }

  /// 按状态统计数量，用于 AI 任务统计能力。
  Future<Map<String, int>> countByStatus({DateTime? from, DateTime? to}) async {
    final args = <Object?>[];
    var where = 'WHERE 1 = 1';
    if (from != null) {
      where += ' AND i.scheduled_at >= ?';
      args.add(DateTimeUtils.toUtcMs(from));
    }
    if (to != null) {
      where += ' AND i.scheduled_at <= ?';
      args.add(DateTimeUtils.toUtcMs(to));
    }
    final rows = await _db.rawQuery(
      'SELECT i.status AS status, COUNT(*) AS c FROM task_instances i '
      'INNER JOIN tasks t ON t.id = i.task_id AND t.deleted_at IS NULL '
      '$where GROUP BY i.status',
      args,
    );
    return <String, int>{
      for (final row in rows)
        (row['status'] as String): (row['c'] as int?) ?? 0,
    };
  }

  /// 由某条执行记录派生的、仍未处理的后续任务。
  ///
  /// 用于「生成下次待办」的重复提交防护与重复提示。
  Future<List<TaskInstance>> findGeneratedFrom(String sourceInstanceId) async {
    final rows = await _db.rawQuery(
      '$_baseSelect '
      "WHERE t.source_task_instance_id = ? AND i.status IN ('pending','snoozed') "
      'ORDER BY i.scheduled_at ASC',
      <Object?>[sourceInstanceId],
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 指定任务定义集合的执行记录，用于任务链展示。
  Future<List<TaskInstance>> findByTaskIds(List<String> taskIds) async {
    if (taskIds.isEmpty) return const <TaskInstance>[];
    final placeholders = List.filled(taskIds.length, '?').join(',');
    final rows = await _db.rawQuery(
      '$_baseSelectWithDeleted WHERE i.task_id IN ($placeholders) '
      'ORDER BY i.scheduled_at ASC',
      taskIds,
    );
    return rows.map(TaskInstance.fromMap).toList(growable: false);
  }

  /// 删除指定状态的执行记录（用于编辑任务时清理尚未触发的计划）。
  Future<int> deleteByTask(
    String taskId, {
    required Set<TaskStatus> statuses,
  }) async {
    if (statuses.isEmpty) return 0;
    final placeholders = List.filled(statuses.length, '?').join(',');
    return _db.delete(
      table,
      where: 'task_id = ? AND status IN ($placeholders)',
      whereArgs: <Object?>[taskId, ...statuses.map((s) => s.wire)],
    );
  }

  Future<int> countAll() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS c FROM $table');
    return (rows.first['c'] as int?) ?? 0;
  }

  _WhereClause _buildWhere({
    String? keyword,
    Set<TaskStatus> statuses = const <TaskStatus>{},
    Set<String> categoryIds = const <String>{},
    DateTime? from,
    DateTime? to,
    RepeatType? repeatType,
  }) {
    final conditions = <String>[];
    final args = <Object?>[];

    if (keyword != null && keyword.trim().isNotEmpty) {
      final pattern = _likePattern(keyword.trim());
      conditions.add(
        "(i.title_snapshot LIKE ? ESCAPE '\\' "
        "OR IFNULL(i.description_snapshot, '') LIKE ? ESCAPE '\\')",
      );
      args
        ..add(pattern)
        ..add(pattern);
    }
    if (statuses.isNotEmpty) {
      final placeholders = List.filled(statuses.length, '?').join(',');
      conditions.add('i.status IN ($placeholders)');
      args.addAll(statuses.map((status) => status.wire));
    }
    if (categoryIds.isNotEmpty) {
      final placeholders = List.filled(categoryIds.length, '?').join(',');
      conditions.add('i.category_id IN ($placeholders)');
      args.addAll(categoryIds);
    }
    if (from != null) {
      conditions.add('i.scheduled_at >= ?');
      args.add(DateTimeUtils.toUtcMs(from));
    }
    if (to != null) {
      conditions.add('i.scheduled_at <= ?');
      args.add(DateTimeUtils.toUtcMs(to));
    }
    if (repeatType != null) {
      conditions.add('t.repeat_type = ?');
      args.add(repeatType.wire);
    }

    return _WhereClause(
      conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}',
      args,
    );
  }

  static String _orderBy(TaskSort sort) {
    switch (sort) {
      case TaskSort.scheduledDesc:
        return 'i.scheduled_at DESC';
      case TaskSort.scheduledAsc:
        return 'i.scheduled_at ASC';
      case TaskSort.completedDesc:
        return 'i.completed_at IS NULL, i.completed_at DESC, i.scheduled_at DESC';
    }
  }

  /// 转义 LIKE 通配符，避免用户输入 `%` 造成全表匹配。
  static String _likePattern(String keyword) {
    final escaped = keyword
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    return '%$escaped%';
  }
}

class _WhereClause {
  const _WhereClause(this.sql, this.args);

  final String sql;
  final List<Object?> args;
}
