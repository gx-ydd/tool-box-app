import '../../data/models/ai_task_operation.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/chat_session.dart';

/// AI 助手页面状态。
///
/// 只描述「界面需要看到什么」，不包含任何业务逻辑与 IO。
/// 可变字段用 `T? Function()?` 形式的 copyWith，以便显式置空
/// （例如清空 `errorMessage` / `activeTool`）。
class ChatState {
  const ChatState({
    this.messages = const <ChatMessage>[],
    this.sessions = const <ChatSession>[],
    this.operations = const <AiTaskOperation>[],
    this.sessionId,
    this.isGenerating = false,
    this.errorMessage,
    this.activeTool,
    this.streamingMessageId,
    this.noticeMessage,
    this.executingOperationId,
    this.configured = false,
    this.privacyAccepted = true,
    this.isLoading = true,
  });

  final List<ChatMessage> messages;
  final List<ChatSession> sessions;

  /// 当前会话内的 AI 操作计划（确认卡片数据来源）。
  final List<AiTaskOperation> operations;
  final String? sessionId;
  final bool isGenerating;
  final String? errorMessage;

  /// 当前正在执行的本地工具（用于展示「正在查询本地任务」）。
  final String? activeTool;
  final String? streamingMessageId;

  /// 操作成功后的提示文案（非错误）。
  final String? noticeMessage;

  /// 正在执行的操作计划 ID，用于禁用重复点击。
  final String? executingOperationId;
  final bool configured;
  final bool privacyAccepted;
  final bool isLoading;

  bool get isEmpty => messages.isEmpty;

  List<AiTaskOperation> operationsOf(String messageId) => operations
      .where((operation) => operation.messageId == messageId)
      .toList(growable: false);

  ChatState copyWith({
    List<ChatMessage>? messages,
    List<ChatSession>? sessions,
    List<AiTaskOperation>? operations,
    String? Function()? sessionId,
    bool? isGenerating,
    String? Function()? errorMessage,
    String? Function()? activeTool,
    String? Function()? streamingMessageId,
    String? Function()? noticeMessage,
    String? Function()? executingOperationId,
    bool? configured,
    bool? privacyAccepted,
    bool? isLoading,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      sessions: sessions ?? this.sessions,
      operations: operations ?? this.operations,
      sessionId: sessionId != null ? sessionId() : this.sessionId,
      isGenerating: isGenerating ?? this.isGenerating,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      activeTool: activeTool != null ? activeTool() : this.activeTool,
      streamingMessageId: streamingMessageId != null
          ? streamingMessageId()
          : this.streamingMessageId,
      noticeMessage: noticeMessage != null
          ? noticeMessage()
          : this.noticeMessage,
      executingOperationId: executingOperationId != null
          ? executingOperationId()
          : this.executingOperationId,
      configured: configured ?? this.configured,
      privacyAccepted: privacyAccepted ?? this.privacyAccepted,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}
