import 'dart:math' as math;

import '../../../core/exceptions/app_exception.dart';
import '../../../core/utils/logger_utils.dart';
import '../data/models/ai_config.dart';
import '../data/repositories/ai_config_repository.dart';
import 'openai_client.dart';

/// 一次文本补全的结果。
class AiTextResult {
  const AiTextResult({
    required this.content,
    this.reasoningContent = '',
    this.finishReason,
  });

  final String content;

  /// 推理模型单独返回的思考内容；正文为空时可能包含完整答案。
  final String reasoningContent;

  /// 模型结束原因；`length` 表示输出被截断。
  final String? finishReason;

  bool get isTruncated => finishReason == 'length';
}

/// 「纯文本补全」抽象。
///
/// 资产结构化等场景只需要一次性文本结果，不需要流式与工具调用，
/// 通过该接口复用用户已配置的 OpenAI 兼容服务，也方便测试注入假实现。
abstract class AiTextClient {
  Future<AiTextResult> complete({
    required String systemPrompt,
    required String userPrompt,
    bool jsonMode,
  });
}

/// 基于现有 AI 配置的文本补全实现。
///
/// 约定：
/// - 关闭流式与工具调用，避免结构化解析混入增量事件；
/// - 使用较低温度，减少模型「创作」原文中不存在的字段；
/// - 结构化场景默认请求 `response_format = json_object`，
///   若服务不支持（部分兼容实现返回 400）则去掉该参数重试一次，
///   退化为提示词约束；
/// - 未配置时抛出可直接展示的校验错误，由页面引导用户去配置。
class OpenAiTextClient implements AiTextClient {
  OpenAiTextClient({
    required AiConfigRepository configRepository,
    required OpenAiClient client,
    this.temperature = 0.1,
    this.minMaxTokens = 2048,
  }) : _configRepository = configRepository,
       _client = client;

  final AiConfigRepository _configRepository;
  final OpenAiClient _client;
  final double temperature;

  /// 结构化输出的最小 token 预算。
  ///
  /// 资产清单往往包含多条记录，默认 1024 很容易把 JSON 截断，
  /// 因此抬高下限；用户配置更大时以用户配置为准。
  final int minMaxTokens;

  @override
  Future<AiTextResult> complete({
    required String systemPrompt,
    required String userPrompt,
    bool jsonMode = false,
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

    final AiConfig requestConfig = config.copyWith(
      temperature: temperature,
      maxTokens: math.max(config.maxTokens, minMaxTokens),
      streamEnabled: false,
      toolsEnabled: false,
    );

    Future<AiTextResult> send({required bool useJsonFormat}) async {
      final response = await _client.complete(
        config: requestConfig,
        apiKey: apiKey,
        messages: <Map<String, dynamic>>[
          <String, dynamic>{'role': 'system', 'content': systemPrompt},
          <String, dynamic>{'role': 'user', 'content': userPrompt},
        ],
        stream: false,
        responseFormat: useJsonFormat
            ? const <String, dynamic>{'type': 'json_object'}
            : null,
      );
      return AiTextResult(
        content: response.content,
        reasoningContent: response.reasoningContent,
        finishReason: response.finishReason,
      );
    }

    if (!jsonMode) {
      return send(useJsonFormat: false);
    }

    try {
      return await send(useJsonFormat: true);
    } on AppException catch (error) {
      // 只有「参数不被接受」（400/422）才值得去掉 response_format 重试；
      // 鉴权、余额、限流、404、5xx、网络超时都直接暴露给用户。
      final unsupported = error.statusCode == 400 || error.statusCode == 422;
      if (!unsupported) rethrow;
      LoggerUtils.w('当前服务不支持 JSON 输出模式，改用提示词约束：${error.message}');
      return send(useJsonFormat: false);
    }
  }
}
