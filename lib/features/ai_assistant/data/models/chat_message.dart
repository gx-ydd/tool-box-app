import '../../../../core/utils/date_time_utils.dart';
import 'chat_session.dart';

/// AI 聊天记录。
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sessionId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.model,
    this.status = ChatMessageStatus.done,
  });

  final String id;
  final String sessionId;
  final ChatRole role;
  final String content;
  final String? model;
  final ChatMessageStatus status;
  final DateTime createdAt;

  bool get isUser => role == ChatRole.user;

  ChatMessage copyWith({
    String? content,
    String? model,
    ChatMessageStatus? status,
  }) {
    return ChatMessage(
      id: id,
      sessionId: sessionId,
      role: role,
      content: content ?? this.content,
      model: model ?? this.model,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'session_id': sessionId,
    'role': role.wire,
    'content': content,
    'model': model,
    'status': status.wire,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
  };

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    return ChatMessage(
      id: map['id'] as String,
      sessionId: map['session_id'] as String,
      role: ChatRole.fromWire(map['role'] as String?),
      content: (map['content'] as String?) ?? '',
      model: map['model'] as String?,
      status: ChatMessageStatus.fromWire(map['status'] as String?),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
    );
  }
}
