import '../../../../core/utils/date_time_utils.dart';

/// 会话角色。
enum ChatRole {
  user('user'),
  assistant('assistant'),
  system('system'),
  tool('tool');

  const ChatRole(this.wire);

  final String wire;

  static ChatRole fromWire(String? value) {
    return ChatRole.values.firstWhere(
      (role) => role.wire == value,
      orElse: () => ChatRole.assistant,
    );
  }
}

/// 消息状态，用于展示发送中/失败/已停止等 UI。
enum ChatMessageStatus {
  sending('sending'),
  streaming('streaming'),
  done('done'),
  failed('failed'),
  stopped('stopped');

  const ChatMessageStatus(this.wire);

  final String wire;

  static ChatMessageStatus fromWire(String? value) {
    return ChatMessageStatus.values.firstWhere(
      (status) => status.wire == value,
      orElse: () => ChatMessageStatus.done,
    );
  }

  bool get isPending =>
      this == ChatMessageStatus.sending || this == ChatMessageStatus.streaming;
}

/// AI 会话。
class ChatSession {
  const ChatSession({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.title,
  });

  final String id;
  final String? title;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayTitle {
    final value = title?.trim();
    if (value == null || value.isEmpty) return '新对话';
    return value;
  }

  ChatSession copyWith({String? Function()? title, DateTime? updatedAt}) {
    return ChatSession(
      id: id,
      title: title != null ? title() : this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'title': title,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory ChatSession.fromMap(Map<String, Object?> map) {
    return ChatSession(
      id: map['id'] as String,
      title: map['title'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}
