import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/ai_task_operation.dart';

/// AI 操作计划表访问对象。
class AiTaskOperationDao {
  AiTaskOperationDao(this._db);

  final Database _db;

  static const String table = 'ai_task_operations';

  Future<void> insert(AiTaskOperation operation) async {
    await _db.insert(
      table,
      operation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<void> update(AiTaskOperation operation) async {
    await _db.update(
      table,
      operation.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[operation.id],
    );
  }

  Future<AiTaskOperation?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AiTaskOperation.fromMap(rows.first);
  }

  /// 某条消息关联的全部操作（按创建时间升序）。
  Future<List<AiTaskOperation>> listByMessage(String messageId) async {
    final rows = await _db.query(
      table,
      where: 'message_id = ?',
      whereArgs: <Object?>[messageId],
      orderBy: 'created_at ASC',
    );
    return rows.map(AiTaskOperation.fromMap).toList(growable: false);
  }

  /// 某个会话的全部操作，用于恢复历史卡片状态。
  Future<List<AiTaskOperation>> listBySession(String sessionId) async {
    final rows = await _db.query(
      table,
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      orderBy: 'created_at ASC',
    );
    return rows.map(AiTaskOperation.fromMap).toList(growable: false);
  }

  /// 把已超过有效期且仍待确认的计划标记为过期。
  Future<int> expirePending({DateTime? now}) async {
    final current = now ?? DateTime.now();
    return _db.update(
      table,
      <String, Object?>{'status': AiOperationStatus.expired.wire},
      where: 'status = ? AND expires_at < ?',
      whereArgs: <Object?>[
        AiOperationStatus.pendingConfirmation.wire,
        DateTimeUtils.toUtcMs(current),
      ],
    );
  }

  /// 列出全部待确认计划（用于扫描缺少版本快照的旧计划）。
  Future<List<AiTaskOperation>> listPending() async {
    final rows = await _db.query(
      table,
      where: 'status = ?',
      whereArgs: <Object?>[AiOperationStatus.pendingConfirmation.wire],
    );
    return rows.map(AiTaskOperation.fromMap).toList(growable: false);
  }

  /// 原子地「抢占」待确认计划：只有一次调用能把它从 pending 改为 executing。
  ///
  /// 这是防止重复确认的唯一可靠手段：先读后写会让两个并发确认都通过校验。
  /// 返回 true 表示本次调用获得执行权。
  Future<bool> claimForExecution(String id, DateTime now) async {
    final affected = await _db.update(
      table,
      <String, Object?>{
        'status': AiOperationStatus.executing.wire,
        'confirmed_at': DateTimeUtils.toUtcMs(now),
      },
      where: 'id = ? AND status = ?',
      whereArgs: <Object?>[id, AiOperationStatus.pendingConfirmation.wire],
    );
    return affected == 1;
  }
}
