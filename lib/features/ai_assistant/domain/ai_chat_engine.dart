import 'package:dio/dio.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/localization/app_error_messages.dart';
import '../../../core/security/ai_outbound_guard.dart';
import '../../../core/utils/logger_utils.dart';
import '../data/models/ai_config.dart';
import 'ai_tool_registry.dart';
import 'local_task_query_service.dart';
import 'openai_client.dart';

/// AI 对话引擎。
///
/// 负责：
/// - 组装消息（系统提示词 + 历史 + 当前提问）；
/// - 处理 Tool Calling 多轮循环；
/// - 在模型不支持工具调用时降级为"本地上下文注入"模式。
class AiChatEngine {
  AiChatEngine({
    required OpenAiClient client,
    required AiToolRegistry toolRegistry,
    required LocalTaskQueryService queryService,
  }) : _client = client,
       _toolRegistry = toolRegistry,
       _queryService = queryService;

  final OpenAiClient _client;
  final AiToolRegistry _toolRegistry;
  final LocalTaskQueryService _queryService;

  /// 发起一轮完整对话（可能包含多次工具调用）。
  ///
  /// [onDelta] 用于流式增量渲染；[onToolCall] 用于向 UI 提示"正在查询本地任务"。
  Future<String> run({
    required AiConfig config,
    required String apiKey,
    required String systemPrompt,
    required List<Map<String, dynamic>> history,
    required String userMessage,
    required String sessionId,
    required String messageId,
    required void Function(String delta) onDelta,
    void Function(String toolName)? onToolCall,
    CancelToken? cancelToken,
  }) async {
    var toolsEnabled = config.toolsEnabled;
    var currentSystem = systemPrompt;

    // 把操作计划绑定到当前消息，便于聊天页恢复确认卡片。
    _toolRegistry.bindContext(
      AiToolContext(sessionId: sessionId, messageId: messageId),
    );

    if (!toolsEnabled) {
      currentSystem = await _withLocalContext(systemPrompt);
    }

    final conversation = <Map<String, dynamic>>[
      <String, dynamic>{'role': 'system', 'content': currentSystem},
      ...history,
      <String, dynamic>{'role': 'user', 'content': userMessage},
    ];

    var lastContent = '';

    try {
      for (var round = 0; round <= AppConstants.maxToolRounds; round++) {
        final LlmResponse response;
        try {
          response = await _client.complete(
            config: config,
            apiKey: apiKey,
            messages: conversation,
            tools: toolsEnabled ? _toolRegistry.schemas : null,
            onDelta: onDelta,
            cancelToken: cancelToken,
          );
        } on AppException catch (error) {
          // 部分模型/服务不支持 tools 参数，收到 400 后降级为上下文注入。
          if (toolsEnabled && _isToolUnsupported(error)) {
            LoggerUtils.w('模型不支持 Tool Calling，降级为本地上下文注入模式');
            toolsEnabled = false;
            currentSystem = await _withLocalContext(systemPrompt);
            conversation[0] = <String, dynamic>{
              'role': 'system',
              'content': currentSystem,
            };
            continue;
          }
          rethrow;
        }

        lastContent = response.content;

        if (!response.hasToolCalls) {
          return lastContent;
        }

        conversation.add(<String, dynamic>{
          'role': 'assistant',
          'content': response.content.isEmpty ? null : response.content,
          'tool_calls': response.toolCalls
              .map(
                (call) => <String, dynamic>{
                  'id': call.id,
                  'type': 'function',
                  'function': <String, dynamic>{
                    'name': call.name,
                    'arguments': call.arguments,
                  },
                },
              )
              .toList(growable: false),
        });

        for (final call in response.toolCalls) {
          onToolCall?.call(call.name);
          final result = await _toolRegistry.execute(call.name, call.arguments);
          // 工具结果可能包含知识库正文或业务字段：进入对话历史前先脱敏，
          // 避免凭证随后续轮次再次发往模型。
          final safeResult = AiOutboundGuard.sanitizeJsonString(result);
          conversation.add(<String, dynamic>{
            'role': 'tool',
            'tool_call_id': call.id,
            'name': call.name,
            'content': safeResult,
          });
        }
      }

      // 达到工具调用轮数上限，返回已有内容并追加说明。
      LoggerUtils.w('工具调用达到轮数上限，返回当前结果');
      if (lastContent.trim().isEmpty) {
        throw const AppException(
          AppErrorType.server,
          'AI 多次查询后仍未生成回复，请换一种问法重试',
          code: AppErrorMessages.aiNoReply,
        );
      }
      return lastContent;
    } finally {
      _toolRegistry.bindContext(null);
    }
  }

  Future<String> _withLocalContext(String systemPrompt) async {
    try {
      final context = await _queryService.buildContextSummary();
      // 本地业务摘要进入 System Prompt 前脱敏：任务标题/描述可能被用户
      // 粘贴过密钥，不能因为「不是用户当前输入」就跳过检查。
      final safeContext = AiOutboundGuard.sanitizeBusinessData(context);
      return '$systemPrompt\n\n$safeContext';
    } on Object catch (error) {
      LoggerUtils.w('构建本地任务上下文失败：$error');
      return systemPrompt;
    }
  }

  bool _isToolUnsupported(AppException error) {
    if (error.type != AppErrorType.server &&
        error.type != AppErrorType.validation) {
      return false;
    }
    final text = '${error.message} ${error.detail ?? ''}'.toLowerCase();
    final mentionsTool = text.contains('tool');
    final mentionsUnsupported =
        text.contains('not support') ||
        text.contains('unsupported') ||
        text.contains('unknown') ||
        text.contains('invalid') ||
        text.contains('no such');
    return mentionsTool && mentionsUnsupported;
  }
}
