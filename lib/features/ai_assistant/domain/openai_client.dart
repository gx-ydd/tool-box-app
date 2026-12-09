import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../core/localization/app_error_messages.dart';
import '../../../core/security/ai_outbound_guard.dart';
import '../../../core/utils/logger_utils.dart';
import '../data/models/ai_config.dart';

/// 模型返回的工具调用。
class LlmToolCall {
  const LlmToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;

  /// 原始 JSON 字符串参数。
  final String arguments;
}

/// 一次模型调用的结果。
class LlmResponse {
  const LlmResponse({
    this.content = '',
    this.reasoningContent = '',
    this.toolCalls = const <LlmToolCall>[],
    this.finishReason,
  });

  final String content;

  /// 推理模型单独返回的思考内容（`reasoning_content`）。
  ///
  /// 部分服务会把全部输出放在这里、正文为空；
  /// 连接测试与结构化解析需要区分这两种情况。
  final String reasoningContent;

  final List<LlmToolCall> toolCalls;
  final String? finishReason;

  bool get hasToolCalls => toolCalls.isNotEmpty;

  /// 只有推理内容、没有正文（常见于推理模型 + 很小的 max_tokens）。
  bool get isReasoningOnly =>
      content.trim().isEmpty && reasoningContent.trim().isNotEmpty;
}

/// OpenAI 兼容接口客户端。
///
/// 支持 `/v1/chat/completions` 与 `/v1/models`（自动补全 `/v1`），
/// 同时支持流式（SSE）与非流式请求，并在流式过程中累积工具调用参数。
class OpenAiClient {
  OpenAiClient({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  /// 归一化 Chat Completions 端点，避免重复拼接 `/v1`。
  static Uri resolveChatEndpoint(String baseUrl) {
    final normalized = _normalize(baseUrl);
    if (normalized.endsWith('/chat/completions')) return Uri.parse(normalized);
    if (normalized.endsWith('/v1')) {
      return Uri.parse('$normalized/chat/completions');
    }
    return Uri.parse('$normalized/v1/chat/completions');
  }

  /// 归一化模型列表端点。
  static Uri resolveModelsEndpoint(String baseUrl) {
    final normalized = _normalize(baseUrl);
    if (normalized.endsWith('/models')) return Uri.parse(normalized);
    if (normalized.endsWith('/v1')) return Uri.parse('$normalized/models');
    return Uri.parse('$normalized/v1/models');
  }

  static String _normalize(String baseUrl) {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// 发起一次对话补全请求。
  ///
  /// [onDelta] 仅在流式模式下被调用，用于增量渲染。
  /// [userRoleOrigin] 决定 `role=user` 消息的来源：聊天默认按「用户输入」
  /// 处理（命中凭证即阻止发送）；OCR 等系统业务数据传入 businessData，
  /// 只脱敏不阻断。
  ///
  /// 所有消息在发送前都会经过 [AiOutboundGuard]：
  /// 这是模型请求的唯一出口，聊天、历史、System Prompt、工具结果与
  /// OCR 业务数据都必须经过同一道检查。
  Future<LlmResponse> complete({
    required AiConfig config,
    required String apiKey,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    bool? stream,
    Map<String, dynamic>? responseFormat,
    void Function(String delta)? onDelta,
    CancelToken? cancelToken,
    AiOutboundOrigin userRoleOrigin = AiOutboundOrigin.userInput,
  }) async {
    final useStream = stream ?? config.streamEnabled;

    final inspection = AiOutboundGuard.sanitizeMessages(
      messages,
      userOrigin: userRoleOrigin,
    );
    // 工具定义里的描述同样属于出站内容；只脱敏描述，保留 name/parameters。
    final safeTools = AiOutboundGuard.sanitizeToolSchemas(tools);
    if (inspection.findings.isNotEmpty) {
      LoggerUtils.w(
        'AI 出站内容已处理：${AiOutboundGuard.describeFindings(inspection.findings)}',
      );
    }
    final blocked = inspection.findings.where((item) => item.blocking);
    if (blocked.isNotEmpty) {
      final kinds = blocked.map((item) => item.kind.label).toSet().join('、');
      throw AppException(
        AppErrorType.validation,
        '内容中包含疑似认证凭证（$kinds），为避免凭证泄露已阻止发送。'
        '请移除相关链接、密钥或私钥后重试。',
        detail: 'outbound blocked: $kinds',
        code: AppErrorMessages.aiOutboundBlocked,
        params: <String, Object?>{'kinds': kinds},
      );
    }
    final safeMessages = inspection.messages;
    // 真实发送与日志都使用脱敏后的定义，避免两处不一致。
    final outboundTools = safeTools;

    final body = <String, dynamic>{
      'model': config.model,
      'messages': safeMessages,
      'temperature': config.temperature,
      'max_tokens': config.maxTokens,
      if (useStream) 'stream': true,
      if (outboundTools != null && outboundTools.isNotEmpty)
        'tools': outboundTools,
      if (outboundTools != null && outboundTools.isNotEmpty)
        'tool_choice': 'auto',
      'response_format': ?responseFormat,
    };

    final timeout = Duration(seconds: config.timeoutSeconds);
    final options = Options(
      responseType: useStream ? ResponseType.stream : ResponseType.json,
      headers: <String, String>{
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
        'Accept': useStream ? 'text/event-stream' : 'application/json',
      },
      sendTimeout: timeout,
      receiveTimeout: timeout,
    );

    LoggerUtils.d(
      'AI 请求：${resolveChatEndpoint(config.baseUrl)} model=${config.model} '
      'stream=$useStream tools=${tools?.length ?? 0} key=${LoggerUtils.maskSecret(apiKey)}',
    );

    try {
      final response = await _dio.postUri(
        resolveChatEndpoint(config.baseUrl),
        data: body,
        options: options,
        cancelToken: cancelToken,
      );
      if (useStream) {
        return await _parseStream(response, onDelta);
      }
      return _parseJson(response.data);
    } on DioException catch (error) {
      throw mapDioException(error);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      LoggerUtils.e('AI 请求异常', error: error, stackTrace: stackTrace);
      throw const AppException(
        AppErrorType.unknown,
        'AI 请求失败，请稍后重试',
        code: AppErrorMessages.aiFailed,
      );
    }
  }

  /// 获取服务支持的模型列表（部分兼容服务不实现该接口）。
  Future<List<String>> listModels({
    required AiConfig config,
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.getUri(
        resolveModelsEndpoint(config.baseUrl),
        options: Options(
          headers: <String, String>{'Authorization': 'Bearer $apiKey'},
          receiveTimeout: Duration(seconds: config.timeoutSeconds),
        ),
        cancelToken: cancelToken,
      );
      final data = response.data;
      final list = data is Map<String, dynamic> ? data['data'] : null;
      if (list is! List) return const <String>[];
      final models =
          list
              .whereType<Map<String, dynamic>>()
              .map((item) => item['id'])
              .whereType<String>()
              .toList()
            ..sort();
      return models;
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  /// 测试连接：发起一次极短的对话请求，验证地址、密钥与模型可用性。
  Future<String> testConnection({
    required AiConfig config,
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    final response = await complete(
      config: config.copyWith(maxTokens: 16, streamEnabled: false),
      apiKey: apiKey,
      messages: const <Map<String, dynamic>>[
        <String, dynamic>{'role': 'user', 'content': 'ping'},
      ],
      stream: false,
      cancelToken: cancelToken,
    );
    final reply = response.content.trim();
    if (reply.isNotEmpty) return reply;
    if (response.isReasoningOnly) {
      // 推理模型在 16 token 预算下只会输出思考内容，正文为空。
      // 能拿到 200 响应即证明地址、密钥与模型可用，因此判定为连接成功。
      return '连接成功（该模型返回了推理内容、正文为空，属于推理模型的正常表现；'
          '资产识别等结构化功能建议使用普通对话模型）';
    }
    return '连接成功（模型未返回文本内容）';
  }

  LlmResponse _parseJson(dynamic data) {
    final Map<String, dynamic> map;
    if (data is Map<String, dynamic>) {
      map = data;
    } else if (data is String) {
      map = jsonDecode(data) as Map<String, dynamic>;
    } else {
      throw const AppException(
        AppErrorType.server,
        'AI 服务返回了无法识别的数据',
        code: AppErrorMessages.aiBadResponse,
      );
    }

    final error = map['error'];
    if (error != null) {
      throw AppException(
        AppErrorType.server,
        _errorMessage(error) ?? 'AI 服务返回错误',
        code: AppErrorMessages.aiServerError,
      );
    }

    final choices = map['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const AppException(
        AppErrorType.server,
        'AI 服务未返回有效回复',
        code: AppErrorMessages.aiNoChoices,
      );
    }
    final choice = choices.first as Map<String, dynamic>;
    final message = choice['message'] as Map<String, dynamic>?;
    final content = _extractContent(message?['content']);
    final reasoning = _extractContent(
      message?['reasoning_content'] ?? message?['reasoning'],
    );
    final rawToolCalls = message?['tool_calls'];
    final toolCalls = <LlmToolCall>[];
    if (rawToolCalls is List) {
      for (final item in rawToolCalls) {
        if (item is! Map<String, dynamic>) continue;
        final function = item['function'] as Map<String, dynamic>?;
        final name = function?['name'] as String?;
        if (name == null || name.isEmpty) continue;
        toolCalls.add(
          LlmToolCall(
            id: (item['id'] as String?) ?? 'call_${toolCalls.length}',
            name: name,
            arguments: (function?['arguments'] as String?) ?? '{}',
          ),
        );
      }
    }

    return LlmResponse(
      content: content,
      reasoningContent: reasoning,
      toolCalls: toolCalls,
      finishReason: choice['finish_reason'] as String?,
    );
  }

  Future<LlmResponse> _parseStream(
    Response<dynamic> response,
    void Function(String delta)? onDelta,
  ) async {
    final body = response.data;
    if (body is! ResponseBody) {
      throw const AppException(
        AppErrorType.server,
        'AI 服务未返回数据流',
        code: AppErrorMessages.aiEmptyStream,
      );
    }

    final buffer = StringBuffer();
    final reasoningBuffer = StringBuffer();
    final accumulators = <int, _ToolCallAccumulator>{};
    String? finishReason;

    final lines = utf8.decoder
        .bind(body.stream)
        .transform(const LineSplitter());

    await for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || !trimmed.startsWith('data:')) continue;
      final payload = trimmed.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') break;

      final Map<String, dynamic> json;
      try {
        json = jsonDecode(payload) as Map<String, dynamic>;
      } on FormatException {
        continue;
      }

      final error = json['error'];
      if (error != null) {
        throw AppException(
          AppErrorType.server,
          _errorMessage(error) ?? 'AI 服务返回错误',
          code: AppErrorMessages.aiServerError,
        );
      }

      final choices = json['choices'];
      if (choices is! List || choices.isEmpty) continue;
      final choice = choices.first as Map<String, dynamic>;
      if (choice['finish_reason'] is String) {
        finishReason = choice['finish_reason'] as String;
      }

      final delta = choice['delta'] as Map<String, dynamic>?;
      if (delta == null) continue;

      final content = delta['content'];
      if (content is String && content.isNotEmpty) {
        buffer.write(content);
        onDelta?.call(content);
      }

      final reasoning = delta['reasoning_content'] ?? delta['reasoning'];
      if (reasoning is String && reasoning.isNotEmpty) {
        reasoningBuffer.write(reasoning);
      }

      final toolCalls = delta['tool_calls'];
      if (toolCalls is List) {
        for (final item in toolCalls) {
          if (item is! Map<String, dynamic>) continue;
          final index = (item['index'] as num?)?.toInt() ?? 0;
          final accumulator = accumulators.putIfAbsent(
            index,
            () => _ToolCallAccumulator(id: 'call_$index'),
          );
          accumulator.absorb(item);
        }
      }
    }

    return LlmResponse(
      content: buffer.toString(),
      reasoningContent: reasoningBuffer.toString(),
      toolCalls: accumulators.values
          .where((item) => item.name.isNotEmpty)
          .map((item) => item.toToolCall())
          .toList(growable: false),
      finishReason: finishReason,
    );
  }

  /// 兼容 `content` 为字符串、字符串数组或多模态片段数组的返回形式。
  String _extractContent(Object? value) {
    if (value is String) return value;
    if (value is List) {
      final buffer = StringBuffer();
      for (final item in value) {
        if (item is String) {
          buffer.write(item);
          continue;
        }
        if (item is Map) {
          final text = item['text'];
          if (text is String) {
            buffer.write(text);
          } else if (text is Map && text['value'] is String) {
            buffer.write(text['value'] as String);
          }
        }
      }
      return buffer.toString();
    }
    return '';
  }

  String? _errorMessage(Object? error) {
    if (error is String) return error;
    if (error is Map) {
      final message = error['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return null;
  }

  /// 将 Dio 异常转换为统一的业务异常，并完成敏感信息脱敏。
  AppException mapDioException(DioException error) {
    if (error.type == DioExceptionType.cancel) {
      return const AppException(
        AppErrorType.cancelled,
        '已停止生成',
        code: AppErrorMessages.aiCancelled,
      );
    }

    final status = error.response?.statusCode;
    final data = error.response?.data;
    final serverMessage = data is Map
        ? _errorMessage(data['error']) ?? _errorMessage(data['message'])
        : null;
    final detail = serverMessage == null
        ? null
        : LoggerUtils.redact(serverMessage);

    if (status == 401 || status == 403) {
      return AppException(
        AppErrorType.unauthorized,
        'API Key 无效或没有访问权限，请检查配置',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiKeyInvalid,
      );
    }
    if (status == 402) {
      return AppException(
        AppErrorType.insufficientQuota,
        '账户余额不足，请充值后重试',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiQuotaExhausted,
      );
    }
    if (status == 429) {
      return AppException(
        AppErrorType.rateLimited,
        '请求过于频繁或额度受限，请稍后再试',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiRateLimited,
      );
    }
    if (status == 404) {
      return AppException(
        AppErrorType.server,
        '接口地址或模型不存在，请检查 Base URL 与模型名称',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiEndpointNotFound,
      );
    }
    if (status != null && status >= 500) {
      return AppException(
        AppErrorType.server,
        'AI 服务暂时不可用（$status），请稍后重试',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiServerUnavailable,
        params: <String, Object?>{'status': '$status'},
      );
    }
    if (status != null) {
      return AppException(
        AppErrorType.server,
        serverMessage == null ? 'AI 请求失败（$status）' : 'AI 请求失败：$serverMessage',
        detail: detail,
        statusCode: status,
        code: AppErrorMessages.aiServerError,
      );
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const AppException(
          AppErrorType.timeout,
          'AI 请求超时，请检查网络或调大超时时间',
          code: AppErrorMessages.aiTimeout,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
      case DioExceptionType.badResponse:
        return const AppException(
          AppErrorType.network,
          '无法连接到 AI 服务，请检查网络与 Base URL',
          code: AppErrorMessages.aiNetwork,
        );
      case DioExceptionType.cancel:
        return const AppException(
          AppErrorType.cancelled,
          '已停止生成',
          code: AppErrorMessages.aiCancelled,
        );
      default:
        return const AppException(
          AppErrorType.unknown,
          'AI 请求失败，请稍后重试',
          code: AppErrorMessages.aiFailed,
        );
    }
  }
}

/// 流式工具调用参数累积器。
class _ToolCallAccumulator {
  _ToolCallAccumulator({required this.id});

  String id;
  String name = '';
  final StringBuffer arguments = StringBuffer();

  void absorb(Map<String, dynamic> item) {
    final callId = item['id'];
    if (callId is String && callId.isNotEmpty) id = callId;
    final function = item['function'];
    if (function is! Map<String, dynamic>) return;
    final functionName = function['name'];
    if (functionName is String && functionName.isNotEmpty) {
      name = functionName;
    }
    final rawArguments = function['arguments'];
    if (rawArguments is String && rawArguments.isNotEmpty) {
      arguments.write(rawArguments);
    }
  }

  LlmToolCall toToolCall() {
    final raw = arguments.toString();
    return LlmToolCall(id: id, name: name, arguments: raw.isEmpty ? '{}' : raw);
  }
}
