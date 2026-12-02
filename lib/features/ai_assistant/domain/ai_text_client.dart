import 'dart:math' as math;

import '../../../core/exceptions/app_exception.dart';
import '../data/models/ai_config.dart';
import '../data/repositories/ai_config_repository.dart';
import 'openai_client.dart';

/// 「纯文本补全」抽象。
///
/// 资产结构化等场景只需要一次性文本结果，不需要流式与工具调用，
/// 通过该接口复用用户已配置的 OpenAI 兼容服务，也方便测试注入假实现。
abstract class AiTextClient {
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
  });
}

/// 基于现有 AI 配置的文本补全实现。
///
/// 约定：
/// - 关闭流式与工具调用，避免结构化解析混入增量事件；
/// - 使用较低温度，减少模型「创作」原文中不存在的字段；
/// - 未配置时抛出可直接展示的校验错误，由页面引导用户去配置。
class OpenAiTextClient implements AiTextClient {
  OpenAiTextClient({
    required AiConfigRepository configRepository,
    required OpenAiClient client,
    this.temperature = 0.1,
    this.minMaxTokens = 1024,
  }) : _configRepository = configRepository,
       _client = client;

  final AiConfigRepository _configRepository;
  final OpenAiClient _client;
  final double temperature;
  final int minMaxTokens;

  @override
  Future<String> complete({
    required String systemPrompt,
    required String userPrompt,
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

    final response = await _client.complete(
      config: requestConfig,
      apiKey: apiKey,
      messages: <Map<String, dynamic>>[
        <String, dynamic>{'role': 'system', 'content': systemPrompt},
        <String, dynamic>{'role': 'user', 'content': userPrompt},
      ],
      stream: false,
    );
    return response.content;
  }
}
