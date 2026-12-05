import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/storage_keys.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/chat_dao.dart';
import '../../data/models/ai_task_operation.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/chat_session.dart';
import '../../domain/ai_prompts.dart';
import '../../domain/ai_tool_registry.dart';

/// AI 助手页面状态。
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

  /// 当前正在执行的本地工具（用于展示"正在查询本地任务"）。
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

/// AI 对话状态管理：负责会话、消息、流式输出与工具调用提示。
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
        title: _deriveTitle(content),
        createdAt: now,
        updatedAt: now,
      );
      await dao.createSession(session);
      sessionId = session.id;
      sessions = <ChatSession>[session, ...sessions];
    }

    final history = _buildHistory(state.messages);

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
    final categorySummary = await _buildCategorySummary();

    try {
      final reply = await ref
          .read(aiChatEngineProvider)
          .run(
            config: config,
            apiKey: apiKey.trim(),
            systemPrompt: _buildSystemPrompt(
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

  String _buildSystemPrompt({
    required String timezoneName,
    required String? categorySummary,
    String? contextNote,
  }) {
    final base = AiPrompts.system(
      now: DateTime.now(),
      weekday: DateTimeUtils.weekdayLabel(DateTime.now().weekday),
      timezone: timezoneName,
      categorySummary: categorySummary,
    );
    if (contextNote == null || contextNote.trim().isEmpty) return base;
    return '$base\n\n当前页面上下文（由本地应用注入，仅包含业务对象 ID）：\n'
        '${contextNote.trim()}\n'
        '如需读取对象内容，必须调用本地查询工具；查不到时必须如实说明。';
  }

  Future<String?> _buildCategorySummary() async {
    try {
      final categories = await ref
          .read(localTaskQueryServiceProvider)
          .categories();
      if (categories.isEmpty) return null;
      final buffer = StringBuffer();
      for (final item in categories) {
        buffer.writeln(
          '- ${item['name']}（id=${item['category_id']}）：${item['strategy_label']}',
        );
      }
      return buffer.toString();
    } on Object catch (error) {
      LoggerUtils.w('构建分类摘要失败：$error');
      return null;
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
    state = state.copyWith(activeTool: () => _toolLabel(toolName));
  }

  String _toolLabel(String name) {
    switch (name) {
      case AiToolRegistry.getTodayTasks:
        return '正在查询今日任务…';
      case AiToolRegistry.getTasksByDate:
      case AiToolRegistry.getTasksByDateRange:
        return '正在查询指定日期的任务…';
      case AiToolRegistry.getOverdueTasks:
        return '正在查询逾期任务…';
      case AiToolRegistry.getPendingTasks:
        return '正在查询待处理任务…';
      case AiToolRegistry.searchTasks:
        return '正在搜索任务…';
      case AiToolRegistry.getTaskStatistics:
        return '正在统计任务完成情况…';
      case AiToolRegistry.getPlannedRecurringTasks:
        return '正在推算周期任务计划…';
      case AiToolRegistry.getTaskDetails:
        return '正在查询任务详情…';
      case AiToolRegistry.getTaskCategories:
      case AiToolRegistry.getCategoryDetails:
      case AiToolRegistry.getCategoryDefaultReminder:
        return '正在查询任务分类…';
      case AiToolRegistry.prepareCreateTask:
      case AiToolRegistry.prepareBatchCreateTasks:
        return '正在准备新增任务计划…';
      case AiToolRegistry.prepareUpdateTask:
        return '正在准备修改任务计划…';
      case AiToolRegistry.prepareDeleteTask:
      case AiToolRegistry.prepareBatchDeleteTasks:
        return '正在准备删除任务计划…';
      case AiToolRegistry.prepareCompleteTask:
        return '正在准备完成操作…';
      case AiToolRegistry.prepareSnoozeTask:
        return '正在准备延迟操作…';
      case AiToolRegistry.prepareCreateNextTask:
      case AiToolRegistry.prepareCompleteAndCreateNext:
        return '正在准备下次待办计划…';
      case AiToolRegistry.getKnowledgeCategories:
        return '正在查询知识分类…';
      case AiToolRegistry.searchKnowledge:
        return '正在检索知识库…';
      case AiToolRegistry.getKnowledgeDocument:
      case AiToolRegistry.getRelatedKnowledge:
        return '正在读取知识文档…';
      case AiToolRegistry.getAssetRelatedKnowledge:
      case AiToolRegistry.getTaskRelatedKnowledge:
        return '正在查询相关知识…';
      case AiToolRegistry.prepareCreateKnowledge:
        return '正在准备新增知识计划…';
      case AiToolRegistry.prepareUpdateKnowledge:
        return '正在准备修改知识计划…';
      case AiToolRegistry.prepareDeleteKnowledge:
        return '正在准备删除知识计划…';
      case AiToolRegistry.prepareCreateTaskFromKnowledge:
        return '正在准备知识转任务计划…';
      case AiToolRegistry.prepareLinkKnowledgeToAsset:
      case AiToolRegistry.prepareLinkKnowledgeToTask:
        return '正在准备知识关联计划…';
      default:
        return AppStrings.queryingTasks;
    }
  }

  List<Map<String, dynamic>> _buildHistory(List<ChatMessage> messages) {
    final finished = messages
        .where(
          (item) =>
              item.role == ChatRole.user || item.role == ChatRole.assistant,
        )
        .where(
          (item) =>
              item.status == ChatMessageStatus.done ||
              item.status == ChatMessageStatus.stopped,
        )
        .where((item) => item.content.trim().isNotEmpty)
        .toList(growable: false);

    final recent = finished.length > 20
        ? finished.sublist(finished.length - 20)
        : finished;

    return recent
        .map(
          (item) => <String, dynamic>{
            'role': item.role.wire,
            'content': item.content,
          },
        )
        .toList(growable: false);
  }

  String _deriveTitle(String content) {
    final singleLine = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 20) return singleLine;
    return '${singleLine.substring(0, 20)}…';
  }
}

final NotifierProvider<ChatNotifier, ChatState> chatProvider =
    NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);
