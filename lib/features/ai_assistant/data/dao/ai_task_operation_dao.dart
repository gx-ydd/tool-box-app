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
}
