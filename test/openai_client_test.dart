import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_config.dart';
import 'package:zodiac/features/ai_assistant/domain/openai_client.dart';

/// 固定返回指定内容的适配器，用于验证请求/响应解析逻辑。
class _StaticAdapter implements HttpClientAdapter {
  _StaticAdapter(
    this.body, {
    this.statusCode = 200,
    this.contentType = 'text/event-stream',
  });

  final String body;
  final int statusCode;
  final String contentType;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[contentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('端点归一化', () {
    test('补全 /v1/chat/completions', () {
      expect(
        OpenAiClient.resolveChatEndpoint('https://api.openai.com').toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAiClient.resolveChatEndpoint(
          'https://api.openai.com/v1',
        ).toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAiClient.resolveChatEndpoint(
          'https://api.openai.com/v1/',
        ).toString(),
        'https://api.openai.com/v1/chat/completions',
      );
      expect(
        OpenAiClient.resolveChatEndpoint(
          'https://proxy.example.com/v1/chat/completions',
        ).toString(),
        'https://proxy.example.com/v1/chat/completions',
      );
    });

    test('模型列表端点', () {
      expect(
        OpenAiClient.resolveModelsEndpoint(
          'https://api.openai.com/v1',
        ).toString(),
        'https://api.openai.com/v1/models',
      );
      expect(
        OpenAiClient.resolveModelsEndpoint(
          'https://proxy.example.com',
        ).toString(),
        'https://proxy.example.com/v1/models',
      );
    });
  });

  group('流式响应解析', () {
    test('累积文本增量并解析工具调用参数', () async {
      const sse =
          r'''data: {"choices":[{"delta":{"role":"assistant","content":"今天"}}]}

data: {"choices":[{"delta":{"content":"有 2 个任务"}}]}

data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","type":"function","function":{"name":"get_today_tasks","arguments":"{\"date\":"}}]}}]}

data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\"2026-12-01\"}"}}]},"finish_reason":"tool_calls"}]}

data: [DONE]

''';

      final dio = Dio()..httpClientAdapter = _StaticAdapter(sse);
      final client = OpenAiClient(dio: dio);
      final deltas = <String>[];

      final response = await client.complete(
        config: const AiConfig(baseUrl: 'https://example.com/v1'),
        apiKey: 'sk-test-key-123456',
        messages: const <Map<String, dynamic>>[
          <String, dynamic>{'role': 'user', 'content': '今天有哪些任务'},
        ],
        tools: const <Map<String, dynamic>>[
          <String, dynamic>{'type': 'function'},
        ],
        onDelta: deltas.add,
      );

      expect(response.content, '今天有 2 个任务');
      expect(deltas.join(), '今天有 2 个任务');
      expect(response.toolCalls.length, 1);
      expect(response.toolCalls.single.name, 'get_today_tasks');
      expect(response.toolCalls.single.arguments, '{"date":"2026-12-01"}');
      expect(response.finishReason, 'tool_calls');
    });

    test('非流式响应解析 message 与 tool_calls', () async {
      const body = '''
{
  "choices": [
    {
      "message": {
        "role": "assistant",
        "content": "好的",
        "tool_calls": [
          {
            "id": "call_9",
            "type": "function",
            "function": {"name": "get_overdue_tasks", "arguments": "{}"}
          }
        ]
      },
      "finish_reason": "tool_calls"
    }
  ]
}
''';

      final dio = Dio()
        ..httpClientAdapter = _StaticAdapter(
          body,
          contentType: 'application/json',
        );
      final client = OpenAiClient(dio: dio);

      final response = await client.complete(
        config: const AiConfig(baseUrl: 'https://example.com/v1'),
        apiKey: 'sk-test-key-123456',
        messages: const <Map<String, dynamic>>[
          <String, dynamic>{'role': 'user', 'content': '逾期任务'},
        ],
        stream: false,
      );

      expect(response.content, '好的');
      expect(response.toolCalls.single.id, 'call_9');
      expect(response.toolCalls.single.name, 'get_overdue_tasks');
      expect(response.toolCalls.single.arguments, '{}');
    });
  });

  group('异常映射', () {
    test('401 映射为鉴权失败', () async {
      final dio = Dio()
        ..httpClientAdapter = _StaticAdapter(
          '{"error":{"message":"Invalid API key"}}',
          statusCode: 401,
          contentType: 'application/json',
        );
      final client = OpenAiClient(dio: dio);

      await expectLater(
        client.complete(
          config: const AiConfig(baseUrl: 'https://example.com/v1'),
          apiKey: 'sk-invalid',
          messages: const <Map<String, dynamic>>[
            <String, dynamic>{'role': 'user', 'content': 'hi'},
          ],
          stream: false,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
    });

    test('超时映射为 timeout', () {
      final client = OpenAiClient();
      final error = client.mapDioException(
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      expect(error.type, AppErrorType.timeout);
      expect(error.isRetryable, isTrue);
    });

    test('取消映射为 cancelled', () {
      final client = OpenAiClient();
      final error = client.mapDioException(
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.cancel,
        ),
      );
      expect(error.type, AppErrorType.cancelled);
      expect(error.isRetryable, isFalse);
    });

    test('连接失败映射为 network', () {
      final client = OpenAiClient();
      final error = client.mapDioException(
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.connectionError,
        ),
      );
      expect(error.type, AppErrorType.network);
    });

    test('500 映射为服务端异常并保留脱敏信息', () {
      final client = OpenAiClient();
      final error = client.mapDioException(
        DioException(
          requestOptions: RequestOptions(path: '/'),
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: RequestOptions(path: '/'),
            statusCode: 500,
          ),
        ),
      );
      expect(error.type, AppErrorType.server);
      expect(error.message, contains('500'));
    });
  });
}
