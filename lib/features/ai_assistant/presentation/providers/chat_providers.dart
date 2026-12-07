import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/storage_keys.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/chat_dao.dart';
import '../../data/models/ai_task_operation.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/chat_session.dart';
import '../../domain/chat_context_builder.dart';
import 'chat_state.dart';
import 'chat_tool_labels.dart';

export 'chat_state.dart';
export 'chat_tool_labels.dart';

/// AI 对话状态管理：负责会话、消息、流式输出与工具调用提示。
///
/// V3.3.2 起把「上下文组装」交给 [ChatContextBuilder]、把文案交给
/// [chatToolLabel]，本类只保留会话生命周期与流式请求的协调。
/// 业务写入仍然只能通过操作计划 + 用户确认完成。
class ChatNotifier extends Notifier<ChatState> {
  CancelToken? _cancelToken;

  @override
  ChatState build() {
    ref.onDispose(() {
      _cancelToken?.cancel();
    });
    Future<void>.microtask(initialize);
    return const ChatState();
  }

  ChatContextBuilder get _context => ref.read(chatContextBuilderProvider);

  Future<void> initialize() async {
    final configRepository = ref.read(aiConfigRepositoryProvider);
    final configured = await configRepository.isReady();
    final storage = ref.read(storageServiceProvider);
    final privacyAccepted =
        storage.getBool(StorageKeys.aiPrivacyAccepted) ?? false;

    List<ChatSession> sessions = const <ChatSession>[];
    List<ChatMessage> messages = const <ChatMessage>[];
    List<AiTaskOperation> operations = const <AiTaskOperation>[];
    String? activeSessionId;
    try {
      final dao = ref.read(chatDaoProvider);
      sessions = await dao.listSessions();
      if (sessions.isNotEmpty) {
        activeSessionId = sessions.first.id;
        messages = await dao.listMessages(activeSessionId);
        operations = await ref
            .read(aiTaskOperationServiceProvider)
            .listForSession(activeSessionId);
      }
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('加载会话失败', error: error, stackTrace: stackTrace);
    }

    if (!ref.mounted) return;
    state = state.copyWith(
      configured: configured,
      privacyAccepted: privacyAccepted,
      sessions: sessions,
      sessionId: () => activeSessionId,
      messages: messages,
      operations: operations,
      isLoading: false,
    );
  }

  /// 从设置页返回后刷新配置状态。
  Future<void> refreshConfiguration() async {
    final configured = await ref.read(aiConfigRepositoryProvider).isReady();
    if (!ref.mounted) return;
    state = state.copyWith(configured: configured);
  }

  Future<void> acceptPrivacy() async {
    await ref
        .read(storageServiceProvider)
        .setBool(StorageKeys.aiPrivacyAccepted, true);
    if (!ref.mounted) return;
    state = state.copyWith(privacyAccepted: true);
  }

  // -------------------------------------------------------------- 会话管理

  Future<void> newSession() async {
    if (state.isGenerating) stop();
    state = state.copyWith(
      sessionId: () => null,
      messages: const <ChatMessage>[],
      operations: const <AiTaskOperation>[],
      errorMessage: () => null,
      activeTool: () => null,
    );
  }

  Future<void> openSession(String id) async {
    if (state.isGenerating) stop();
    try {
      final dao = ref.read(chatDaoProvider);
      final messages = await dao.listMessages(id);
      final operations = await ref
          .read(aiTaskOperationServiceProvider)
          .listForSession(id);
      if (!ref.mounted) return;
      state = state.copyWith(
        sessionId: () => id,
        messages: messages,
        operations: operations,
        errorMessage: () => null,
      );
    } on Object catch (error) {
      LoggerUtils.w('打开会话失败：$error');
    }
  }

  Future<void> deleteSession(String id) async {
    await ref.read(chatDaoProvider).deleteSession(id);
    final sessions = state.sessions.where((item) => item.id != id).toList();
    if (!ref.mounted) return;
    if (state.sessionId == id) {
      state = state.copyWith(
        sessions: sessions,
        sessionId: () => null,
        messages: const <ChatMessage>[],
        operations: const <AiTaskOperation>[],
      );
    } else {
      state = state.copyWith(sessions: sessions);
    }
  }

  // -------------------------------------------------------------- 发送消息

  Future<void> send(String text, {String? contextNote}) async {
    final content = text.trim();
    if (content.isEmpty || state.isGenerating) return;

    final configRepository = ref.read(aiConfigRepositoryProvider);
    final config = configRepository.load();
    final apiKey = await configRepository.readApiKey();
    if (!config.isConfigured || apiKey == null || apiKey.trim().isEmpty) {
      state = state.copyWith(
        errorMessage: () => AppStrings.assistantNotConfigured,
        configured: false,
      );
      return;
    }

    final dao = ref.read(chatDaoProvider);
    final now = DateTime.now();

    var sessionId = state.sessionId;
    var sessions = state.sessions;
    if (sessionId == null) {
      final session = ChatSession(
        id: IdUtils.next(),
        title: ChatContextBuilder.deriveTitle(content),
        createdAt: now,
        updatedAt: now,
      );
      await dao.createSession(session);
      sessionId = session.id;
      sessions = <ChatSession>[session, ...sessions];
    }

    final history = ChatContextBuilder.buildHistory(state.messages);

    final userMessage = ChatMessage(
      id: IdUtils.next(),
      sessionId: sessionId,
      role: ChatRole.user,
      content: content,
      createdAt: now,
      status: ChatMessageStatus.done,
    );
    final assistantMessage = ChatMessage(
      id: IdUtils.next(),
      sessionId: sessionId,
      role: ChatRole.assistant,
      content: '',
      model: config.model,
      createdAt: now.add(const Duration(milliseconds: 1)),
      status: ChatMessageStatus.streaming,
    );

    await dao.insertMessage(userMessage);
    await dao.insertMessage(assistantMessage);

    if (!ref.mounted) return;
    state = state.copyWith(
      sessionId: () => sessionId,
      sessions: sessions,
      messages: <ChatMessage>[...state.messages, userMessage, assistantMessage],
      isGenerating: true,
      errorMessage: () => null,
      activeTool: () => null,
      streamingMessageId: () => assistantMessage.id,
    );

    _cancelToken = CancelToken();
    final timezone = ref.read(timezoneServiceProvider);
    final categorySummary = await _context.buildCategorySummary();

    try {
      final reply = await ref
          .read(aiChatEngineProvider)
          .run(
            config: config,
            apiKey: apiKey.trim(),
            systemPrompt: ChatContextBuilder.buildSystemPrompt(
              timezoneName: timezone.name,
              categorySummary: categorySummary,
              contextNote: contextNote,
            ),
            history: history,
            userMessage: content,
            sessionId: sessionId,
            messageId: assistantMessage.id,
            onDelta: (delta) => _appendDelta(assistantMessage.id, delta),
            onToolCall: _onToolCall,
            cancelToken: _cancelToken,
          );

      final streamed = _messageById(assistantMessage.id)?.content ?? '';
      final finalContent = streamed.trim().isEmpty ? reply : streamed;
      final finished = assistantMessage.copyWith(
        content: finalContent,
        status: ChatMessageStatus.done,
      );
      await dao.updateMessage(finished);
      await dao.touchSession(sessionId, at: DateTime.now());
      _replaceMessage(finished);
      final operations = await ref
          .read(aiTaskOperationServiceProvider)
          .listForSession(sessionId);
      if (!ref.mounted) return;
      state = state.copyWith(
        operations: operations,
        isGenerating: false,
        activeTool: () => null,
        streamingMessageId: () => null,
      );
    } on AppException catch (error) {
      await _failMessage(dao: dao, message: assistantMessage, error: error);
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('AI 对话异常', error: error, stackTrace: stackTrace);
      await _failMessage(
        dao: dao,
        message: assistantMessage,
        error: const AppException(AppErrorType.unknown, 'AI 回复失败，请稍后重试'),
      );
    } finally {
      _cancelToken = null;
    }
  }

  Future<void> _failMessage({
    required ChatDao dao,
    required ChatMessage message,
    required AppException error,
  }) async {
    final stopped = error.type == AppErrorType.cancelled;
    final current = _messageById(message.id) ?? message;
    final status = stopped
        ? ChatMessageStatus.stopped
        : ChatMessageStatus.failed;
    final failed = current.copyWith(
      content: current.content.isEmpty
          ? (stopped ? '已停止生成' : '')
          : current.content,
      status: status,
    );
    try {
      await dao.updateMessage(failed);
    } on Object catch (updateError) {
      LoggerUtils.w('更新消息状态失败：$updateError');
    }
    _replaceMessage(failed);
    if (!ref.mounted) return;
    state = state.copyWith(
      isGenerating: false,
      activeTool: () => null,
      streamingMessageId: () => null,
      errorMessage: () => stopped ? null : error.message,
    );
  }

  /// 停止生成。
  void stop() {
    _cancelToken?.cancel();
  }

  /// 重新生成最后一条回复。
  Future<void> regenerate() async {
    if (state.isGenerating) return;
    final messages = state.messages;
    final lastUserIndex = messages.lastIndexWhere((item) => item.isUser);
    if (lastUserIndex < 0) return;

    final userContent = messages[lastUserIndex].content;
    final dao = ref.read(chatDaoProvider);
    final toRemove = messages.sublist(lastUserIndex);
    for (final message in toRemove) {
      await dao.deleteMessage(message.id);
    }
    if (!ref.mounted) return;
    state = state.copyWith(
      messages: messages.sublist(0, lastUserIndex),
      errorMessage: () => null,
    );
    await send(userContent);
  }

  /// 重试上一条失败的消息。
  Future<void> retryLast() async {
    await regenerate();
  }

  // -------------------------------------------------------------- 操作计划

  /// 用户在卡片上点击确认后执行。
  Future<void> executeOperation(AiTaskOperation operation) async {
    if (state.executingOperationId != null) return;
    state = state.copyWith(
      executingOperationId: () => operation.id,
      errorMessage: () => null,
    );
    try {
      final result = await ref
          .read(aiTaskOperationServiceProvider)
          .execute(operation);
      final message = result.resultPayload?['message'];
      if (!ref.mounted) return;
      state = state.copyWith(
        noticeMessage: () => message is String ? message : '操作已执行',
      );
    } on AppException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: () => error.message);
    } on Object {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: () => '操作执行失败，请稍后重试');
    } finally {
      await _reloadOperations();
      if (ref.mounted) {
        state = state.copyWith(executingOperationId: () => null);
      }
    }
  }

  /// 取消尚未执行的操作计划。
  Future<void> cancelOperation(AiTaskOperation operation) async {
    try {
      await ref.read(aiTaskOperationServiceProvider).cancel(operation);
    } on AppException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(errorMessage: () => error.message);
    }
    await _reloadOperations();
  }

  Future<void> _reloadOperations() async {
    final sessionId = state.sessionId;
    if (sessionId == null) return;
    try {
      final operations = await ref
          .read(aiTaskOperationServiceProvider)
          .listForSession(sessionId);
      if (!ref.mounted) return;
      state = state.copyWith(operations: operations);
    } on Object catch (error) {
      LoggerUtils.w('刷新 AI 操作计划失败：$error');
    }
  }

  // -------------------------------------------------------------- 内部方法

  void _appendDelta(String messageId, String delta) {
    if (!ref.mounted || delta.isEmpty) return;
    final index = state.messages.indexWhere((item) => item.id == messageId);
    if (index < 0) return;
    final current = state.messages[index];
    final updated = current.copyWith(
      content: current.content + delta,
      status: ChatMessageStatus.streaming,
    );
    final list = List<ChatMessage>.from(state.messages)..[index] = updated;
    state = state.copyWith(messages: list);
  }

  void _replaceMessage(ChatMessage message) {
    if (!ref.mounted) return;
    final index = state.messages.indexWhere((item) => item.id == message.id);
    if (index < 0) return;
    final list = List<ChatMessage>.from(state.messages)..[index] = message;
    state = state.copyWith(messages: list);
  }

  ChatMessage? _messageById(String id) {
    for (final message in state.messages) {
      if (message.id == id) return message;
    }
    return null;
  }

  void _onToolCall(String toolName) {
    if (!ref.mounted) return;
    state = state.copyWith(activeTool: () => chatToolLabel(toolName));
  }
}

final NotifierProvider<ChatNotifier, ChatState> chatProvider =
    NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);
