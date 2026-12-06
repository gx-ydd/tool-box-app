import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/security/ai_outbound_guard.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../../ai_assistant/data/repositories/ai_config_repository.dart';
import '../../../ai_assistant/domain/openai_client.dart';
import 'asset_ai_budget.dart';
import 'asset_context_error.dart';

/// 资产 AI 分析的单次请求结果。
class AssetAiCompletion {
  const AssetAiCompletion({
    required this.content,
    required this.reasoningContent,
    required this.finishReason,
    required this.error,
    required this.estimatedInputTokens,
  });

  final String content;
  final String reasoningContent;
  final String? finishReason;

  /// 失败时携带的错误分类；成功时为 null。
  final AssetAiError? error;

  /// 估算的输入 Token 数（用于诊断与预算回填）。
  final int estimatedInputTokens;

  bool get isTruncated => finishReason == 'length';
  bool get isSuccess => error == null && content.trim().isNotEmpty;
}

/// 资产识别专用 AI 客户端抽象。
///
/// 与聊天用的 [AiTextClient] 完全解耦：
/// - 不携带聊天历史；
/// - 不携带任务 Tool Calling 定义；
/// - 不复用运维任务助手完整 System Prompt；
/// - 仅发送「精简资产分析 System Prompt + 当前批次 TSV 数据」两条消息。
abstract class AssetAiClient {
  Future<AssetAiCompletion> complete({
    required String systemPrompt,
    required String userPayload,
    required int maxOutputTokens,
    bool jsonMode,
    CancelToken? cancelToken,
  });
}

/// 基于 OpenAI 兼容接口的资产识别客户端实现。
///
/// 复用用户已配置的：
/// - API Key（SecureStorage）；
/// - Base URL / Model / 超时 / 异常处理（[OpenAiClient]）。
///
/// **不复用**：聊天历史、任务工具、运维 System Prompt。
class OpenAiAssetClient implements AssetAiClient {
  OpenAiAssetClient({
    required AiConfigRepository configRepository,
    required OpenAiClient client,
    required AiTokenBudgetService budgetService,
    this.temperature = 0.1,
  }) : _configRepository = configRepository,
       _client = client,
       _budgetService = budgetService;

  final AiConfigRepository _configRepository;
  final OpenAiClient _client;
  final AiTokenBudgetService _budgetService;
  final double temperature;

  static const AssetAiErrorClassifier _errorClassifier =
      AssetAiErrorClassifier();

  @override
  Future<AssetAiCompletion> complete({
    required String systemPrompt,
    required String userPayload,
    required int maxOutputTokens,
    bool jsonMode = true,
    CancelToken? cancelToken,
  }) async {
    final config = _configRepository.load();
    if (!config.isConfigured) {
      throw const AppException(
        AppErrorType.validation,
        '尚未配置 AI 服务，请先到「设置 - AI 服务配置」完成配置',
      );
    }
    final apiKey = await _configRepository.readApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw const AppException(
        AppErrorType.validation,
        '尚未填写 API Key，请先完成 AI 配置',
      );
    }

    final effectiveMaxOutput = math.max(
      maxOutputTokens,
      _budgetService.config.maxOutputTokens,
    );

    final requestConfig = config.copyWith(
      temperature: temperature,
      maxTokens: effectiveMaxOutput,
      streamEnabled: false,
      toolsEnabled: false,
    );

    final inputEstimate =
        _budgetService.estimate(systemPrompt) +
        _budgetService.estimate(userPayload);

    Future<AssetAiCompletion> send({required bool useJsonFormat}) async {
      try {
        final response = await _client.complete(
          config: requestConfig,
          apiKey: apiKey,
          messages: <Map<String, dynamic>>[
            <String, dynamic>{'role': 'system', 'content': systemPrompt},
            <String, dynamic>{'role': 'user', 'content': userPayload},
          ],
          stream: false,
          responseFormat: useJsonFormat
              ? const <String, dynamic>{'type': 'json_object'}
              : null,
          cancelToken: cancelToken,
          // OCR 文本属于系统业务数据：命中凭证时只脱敏，不阻断整批识别。
          userRoleOrigin: AiOutboundOrigin.businessData,
        );

        // 输出被 finish_reason=length 截断。
        if (response.finishReason == 'length') {
          return AssetAiCompletion(
            content: response.content,
            reasoningContent: response.reasoningContent,
            finishReason: response.finishReason,
            error: _errorClassifier.outputTruncated(),
            estimatedInputTokens: inputEstimate.tokens,
          );
        }

        return AssetAiCompletion(
          content: response.content,
          reasoningContent: response.reasoningContent,
          finishReason: response.finishReason,
          error: null,
          estimatedInputTokens: inputEstimate.tokens,
        );
      } on AppException catch (error) {
        // 上下文超限：从 detail/message 中精确识别，触发自动拆分。
        final contextError = _errorClassifier.maybeContextLengthFromBody(
          statusCode: error.statusCode ?? 0,
          body: '${error.message} ${error.detail ?? ''}',
        );
        if (contextError != null) {
          return AssetAiCompletion(
            content: '',
            reasoningContent: '',
            finishReason: null,
            error: contextError,
            estimatedInputTokens: inputEstimate.tokens,
          );
        }
        final classified = _errorClassifier.fromAppException(error);
        return AssetAiCompletion(
          content: '',
          reasoningContent: '',
          finishReason: null,
          error: classified,
          estimatedInputTokens: inputEstimate.tokens,
        );
      }
    }

    if (!jsonMode) {
      return send(useJsonFormat: false);
    }

    try {
      final result = await send(useJsonFormat: true);
      // response_format 不被支持（400/422）时降级为提示词约束，只重试一次。
      if (result.error != null &&
          result.error!.kind == AssetAiErrorKind.badRequest) {
        LoggerUtils.w('当前服务不支持 JSON 输出模式，改用提示词约束');
        return send(useJsonFormat: false);
      }
      return result;
    } on AppException catch (error) {
      final unsupported = error.statusCode == 400 || error.statusCode == 422;
      if (!unsupported) {
        return AssetAiCompletion(
          content: '',
          reasoningContent: '',
          finishReason: null,
          error: _errorClassifier.fromAppException(error),
          estimatedInputTokens: inputEstimate.tokens,
        );
      }
      LoggerUtils.w('当前服务不支持 JSON 输出模式，改用提示词约束：${error.message}');
      return send(useJsonFormat: false);
    }
  }
}
