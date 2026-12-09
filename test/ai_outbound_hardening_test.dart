import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/ai_outbound_guard.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_config.dart';
import 'package:zodiac/features/ai_assistant/domain/openai_client.dart';

/// V3.4.2 / F01 + F02：结构化检查的反向测试。
///
/// 全部使用合成占位值（`demo-value-0001`），命中依赖字段名与结构，
/// 不依赖任何真实格式的密钥串。
const String _demoValue = 'demo-value-0001';

/// 记录实际发出的请求体。
class _CapturingAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    bodies.add((options.data as Map).cast<String, dynamic>());
    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{
        'choices': <Map<String, dynamic>>[
          <String, dynamic>{
            'message': <String, dynamic>{'content': 'ok'},
            'finish_reason': 'stop',
          },
        ],
      }),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('F01 普通聊天中的结构化凭证', () {
    test('聊天输入里的 JSON 对象按字段脱敏，且输出仍是合法 JSON', () {
      final raw = jsonEncode(<String, dynamic>{
        'api_key': _demoValue,
        'nickname': '小王',
        'asset_id': '123e4567-e89b-12d3-a456-426614174000',
      });

      final inspection = AiOutboundGuard.inspect(
        raw,
        origin: AiOutboundOrigin.userInput,
      );

      expect(
        inspection.kinds,
        contains(SensitiveCredentialKind.sensitiveField),
      );
      expect(inspection.text, isNot(contains(_demoValue)));
      // 关键：结构化输出必须仍然可以被解析，不能被字符串替换改坏。
      final decoded = jsonDecode(inspection.text) as Map<String, dynamic>;
      expect(decoded['api_key'], AiOutboundGuard.redacted);
      expect(decoded['nickname'], '小王');
      expect(
        decoded['asset_id'],
        '123e4567-e89b-12d3-a456-426614174000',
        reason: 'UUID 属于正常业务标识，不得误伤',
      );
      expect(inspection.blocked, isTrue, reason: '用户当前输入命中凭证必须阻止');
    });

    test('JSON 数组与 Markdown 代码块内的 JSON 同样被识别', () {
      final raw =
          '配置如下：\n```json\n'
          '[{"api_key": "$_demoValue", "host": "10.0.0.1"}]\n'
          '```\n请帮我看看';
      final inspection = AiOutboundGuard.inspect(
        raw,
        origin: AiOutboundOrigin.businessData,
      );

      expect(inspection.text, isNot(contains(_demoValue)));
      expect(inspection.text, contains('```json'));
      expect(inspection.text, contains('10.0.0.1'));
      final start = inspection.text.indexOf('[{');
      final end = inspection.text.indexOf('}]') + 2;
      final decoded = jsonDecode(inspection.text.substring(start, end)) as List;
      expect((decoded.single as Map)['api_key'], AiOutboundGuard.redacted);
    });

    test('引号包裹、含空格与特殊符号的值不会被截断', () {
      final samples = <String>[
        'api_key: "value with space"',
        "api_key: 'value with space'",
        'export API_KEY="value with space"',
        'api_key: abc@123#def',
      ];
      for (final sample in samples) {
        final inspection = AiOutboundGuard.inspect(
          sample,
          origin: AiOutboundOrigin.businessData,
        );
        expect(inspection.hasFindings, isTrue, reason: '未识别：$sample');
        expect(inspection.text, isNot(contains('with space')));
        expect(inspection.text, isNot(contains('abc@123#def')));
      }
    });

    test('正常业务标识不被误判', () {
      const raw =
          '任务 ID 550e8400-e29b-41d4-a716-446655440000，'
          '资产 ID asset-123，IP 192.168.1.10，数量 123456';
      final inspection = AiOutboundGuard.inspect(
        raw,
        origin: AiOutboundOrigin.userInput,
      );
      expect(inspection.findings, isEmpty);
      expect(inspection.text, raw);
    });
  });
  group('F02 统一结构化检查', () {
    test('工具参数 JSON：字段名与字段值同时检查，结构保持合法', () {
      final result = AiOutboundGuard.sanitizeMessages(<Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'assistant',
          'tool_calls': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'call_abc123',
              'type': 'function',
              'index': 0,
              'function': <String, dynamic>{
                'name': 'create_task',
                'arguments': jsonEncode(<String, dynamic>{
                  'title': '部署',
                  'credential': _demoValue,
                  'nested': <String, dynamic>{'api_key': _demoValue},
                }),
              },
            },
          ],
        },
      ]);

      final call = (result.messages.single['tool_calls'] as List).single as Map;
      final function = call['function'] as Map;
      expect(call['id'], 'call_abc123', reason: 'Tool Call ID 必须原样保留');
      expect(call['type'], 'function');
      expect(call['index'], 0);
      expect(function['name'], 'create_task');
      final args =
          jsonDecode(function['arguments'] as String) as Map<String, dynamic>;
      expect(args['title'], '部署');
      expect(args['credential'], AiOutboundGuard.redacted);
      expect((args['nested'] as Map)['api_key'], AiOutboundGuard.redacted);
    });

    test('工具返回 JSON 与厂商扩展字段的嵌套 List 都被检查', () {
      final result = AiOutboundGuard.sanitizeMessages(<Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'tool',
          'tool_call_id': 'call_abc123',
          'name': 'search',
          'content': jsonEncode(<String, dynamic>{
            'items': <Map<String, dynamic>>[
              <String, dynamic>{'title': '说明', 'api_key': _demoValue},
            ],
          }),
          'vendor_extension': <String, dynamic>{
            'chunks': <Map<String, dynamic>>[
              <String, dynamic>{
                'text': '正常内容',
                'meta': <String, dynamic>{'api_key': _demoValue},
              },
            ],
          },
        },
      ]);

      final message = result.messages.single;
      final serialized = jsonEncode(message);
      expect(serialized, isNot(contains(_demoValue)));
      expect(message['tool_call_id'], 'call_abc123');
      final content =
          jsonDecode(message['content'] as String) as Map<String, dynamic>;
      expect((content['items'] as List).single['title'], '说明');
      final chunks = (message['vendor_extension'] as Map)['chunks'] as List;
      expect((chunks.single as Map)['text'], '正常内容');
    });

    test('JSON Schema：属性名与类型保留，default/examples 的实际值被检查', () {
      final tools = AiOutboundGuard.sanitizeToolSchemas(<Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{
            'name': 'save_credential',
            'parameters': <String, dynamic>{
              'type': 'object',
              'properties': <String, dynamic>{
                'api_key': <String, dynamic>{
                  'type': 'string',
                  'description': '接口密钥',
                  'default': <String, dynamic>{'api_key': _demoValue},
                  'examples': <Map<String, dynamic>>[
                    <String, dynamic>{'api_key': _demoValue},
                  ],
                },
                'count': <String, dynamic>{'type': 'integer'},
              },
              'required': <String>['api_key'],
            },
          },
        },
      ])!;

      final function = tools.single['function'] as Map;
      expect(function['name'], 'save_credential');
      final parameters = function['parameters'] as Map;
      final properties = parameters['properties'] as Map;
      // 参数名与类型声明必须保留，否则模型无法生成合法参数。
      expect(properties.keys, containsAll(<String>['api_key', 'count']));
      final apiKey = properties['api_key'] as Map;
      expect(apiKey['type'], 'string');
      expect(apiKey['description'], '接口密钥');
      expect((apiKey['default'] as Map)['api_key'], AiOutboundGuard.redacted);
      expect(
        ((apiKey['examples'] as List).single as Map)['api_key'],
        AiOutboundGuard.redacted,
      );
      expect(properties['count']['type'], 'integer');
      expect(parameters['required'], <String>['api_key']);
    });

    test('未知结构类型安全降级为脱敏，不猜测内容', () {
      final result = AiOutboundGuard.sanitizeMessages(<Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'user',
          'content': '正常内容',
          'custom_field': DateTime(2026, 12, 9),
        },
      ]);
      expect(result.messages.single['custom_field'], AiOutboundGuard.redacted);
      expect(result.messages.single['content'], '正常内容');
    });
  });

  group('F01/F02 真实请求体', () {
    const config = AiConfig(
      baseUrl: 'https://api.example.com',
      model: 'test-model',
      streamEnabled: false,
    );

    test('聊天 JSON、工具参数与 Schema 默认值都不会落进请求体', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await client.complete(
        config: config,
        apiKey: 'client-side-only',
        userRoleOrigin: AiOutboundOrigin.businessData,
        messages: <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'user',
            'content':
                '这是配置：'
                '${jsonEncode(<String, dynamic>{'api_key': _demoValue})}',
          },
          <String, dynamic>{
            'role': 'assistant',
            'tool_calls': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'call_abc123',
                'type': 'function',
                'function': <String, dynamic>{
                  'name': 'save',
                  'arguments': '{"api_key":"$_demoValue"}',
                },
              },
            ],
          },
          <String, dynamic>{
            'role': 'tool',
            'tool_call_id': 'call_abc123',
            'name': 'save',
            'content': '{"result":"ok"}',
          },
        ],
        tools: <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'function',
            'function': <String, dynamic>{
              'name': 'save',
              'description': '保存',
              'parameters': <String, dynamic>{
                'type': 'object',
                'properties': <String, dynamic>{
                  'api_key': <String, dynamic>{
                    'type': 'string',
                    'default': <String, dynamic>{'api_key': _demoValue},
                  },
                },
              },
            },
          },
        ],
      );

      expect(adapter.bodies, hasLength(1));
      final serialized = jsonEncode(adapter.bodies.single);
      expect(serialized, isNot(contains(_demoValue)));
      // 请求体本身仍是合法 JSON，工具调用配对关系没有被破坏。
      final messages = (adapter.bodies.single['messages'] as List).cast<Map>();
      expect(messages.last['tool_call_id'], 'call_abc123');
      expect(jsonDecode(serialized), isA<Map<String, dynamic>>());
    });

    test('用户输入命中结构化凭证时阻止发送，不产生请求', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await expectLater(
        client.complete(
          config: config,
          apiKey: 'client-side-only',
          messages: <Map<String, dynamic>>[
            <String, dynamic>{
              'role': 'user',
              'content': jsonEncode(<String, dynamic>{'api_key': _demoValue}),
            },
          ],
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('阻止发送'),
          ),
        ),
      );
      expect(adapter.bodies, isEmpty);
    });
  });
}
