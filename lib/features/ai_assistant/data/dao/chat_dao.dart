import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';

/// AI 会话与聊天记录访问对象。
class ChatDao {
  ChatDao(this._db);

  final Database _db;

  static const String sessionTable = 'chat_sessions';
  static const String messageTable = 'chat_messages';

  Future<void> createSession(ChatSession session) async {
    await _db.insert(sessionTable, session.toMap());
  }

  Future<void> updateSession(ChatSession session) async {
    await _db.update(
      sessionTable,
      session.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[session.id],
    );
  }

  Future<ChatSession?> findSession(String id) async {
    final rows = await _db.query(
      sessionTable,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ChatSession.fromMap(rows.first);
  }

  Future<List<ChatSession>> listSessions({int limit = 50}) async {
    final rows = await _db.query(
      sessionTable,
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(ChatSession.fromMap).toList(growable: false);
  }

  Future<void> deleteSession(String id) async {
    await _db.delete(sessionTable, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> clearSessions() async {
    await _db.delete(sessionTable);
  }

  Future<void> insertMessage(ChatMessage message) async {
    await _db.insert(messageTable, message.toMap());
  }

  Future<void> updateMessage(ChatMessage message) async {
    await _db.update(
      messageTable,
      message.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[message.id],
    );
  }

  Future<void> deleteMessage(String id) async {
    await _db.delete(messageTable, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 读取会话消息，按时间升序。
  Future<List<ChatMessage>> listMessages(
    String sessionId, {
    int limit = 200,
  }) async {
    final rows = await _db.query(
      messageTable,
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(ChatMessage.fromMap).toList(growable: false);
  }

  Future<ChatMessage?> lastMessage(String sessionId) async {
    final rows = await _db.query(
      messageTable,
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ChatMessage.fromMap(rows.first);
  }

  /// 将会话中处于发送中的消息标记为失败（用于异常退出后的恢复）。
  Future<void> markPendingMessagesAsFailed(String sessionId) async {
    await _db.update(
      messageTable,
      <String, Object?>{'status': ChatMessageStatus.failed.wire},
      where: "session_id = ? AND status IN ('sending','streaming')",
      whereArgs: <Object?>[sessionId],
    );
  }

  Future<void> touchSession(String id, {String? title, DateTime? at}) async {
    final values = <String, Object?>{
      'updated_at': DateTimeUtils.toUtcMs(at ?? DateTime.now()),
    };
    if (title != null) values['title'] = title;
    await _db.update(
      sessionTable,
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
