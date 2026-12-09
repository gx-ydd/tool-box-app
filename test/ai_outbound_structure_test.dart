import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/ai_outbound_guard.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_config.dart';
import 'package:zodiac/features/ai_assistant/domain/openai_client.dart';

/// 捕获实际发送出去的请求体。
class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter();

  Object? lastBody;
  Map<String, dynamic>? lastHeaders;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastBody = options.data;
    lastHeaders = options.headers.map((key, value) => MapEntry(key, '$value'));
    return ResponseBody.fromString(
      jsonEncode(<String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'message': <String, Object?>{'content': 'ok'},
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

/// 合成凭证：只用于断言它们**不会**出现在请求里，不是真实密钥。
const String _fakeOpenAiKey = 'sk-testFAKE0123456789abcdefghijABCDEFGHIJ';
const String _fakeTotpSecret = 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
const String _fakePassword = 'P@ssw0rd-For-Test-Only-1234';

void main() {
  group('R01 完整请求结构检查', () {
    test('tool_calls 参数中的凭证被脱敏，调用 ID 与函数名保持不变', () {
      final messages = <Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'assistant',
          'content': null,
          'tool_calls': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'call_abc123',
              'type': 'function',
              'function': <String, dynamic>{
                'name': 'query_tasks',
                'arguments': jsonEncode(<String, Object?>{
                  'task_id': 'task-1',
                  'api_key': _fakeOpenAiKey,
                }),
              },
            },
          ],
        },
      ];

      final result = AiOutboundGuard.sanitizeMessages(messages);
      final call =
          (result.messages.single['tool_calls'] as List).single
              as Map<String, dynamic>;
      final function = call['function'] as Map<String, dynamic>;

      // 协议标识必须原样保留，否则模型无法把调用与结果配对。
      expect(call['id'], 'call_abc123');
      expect(call['type'], 'function');
      expect(function['name'], 'query_tasks');

      final arguments = function['arguments'] as String;
      expect(arguments, isNot(contains(_fakeOpenAiKey)));
      // 脱敏后仍然是合法 JSON，且业务字段不丢。
      final decoded = jsonDecode(arguments) as Map<String, dynamic>;
      expect(decoded['task_id'], 'task-1');
      expect(decoded['api_key'], AiOutboundGuard.redacted);
      expect(result.findings, isNotEmpty);
    });

    test('tool 消息的 JSON 内容按字段名脱敏后仍是合法 JSON', () {
      final messages = <Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'tool',
          'tool_call_id': 'call_abc123',
          'name': 'query_tasks',
          'content': jsonEncode(<String, Object?>{
            'count': 1,
            'assets': <Object?>[
              <String, Object?>{
                'asset_id': 'asset-9',
                'name': 'prod-db',
                'ip': '10.0.0.12',
                'password': _fakePassword,
              },
            ],
          }),
        },
      ];

      final result = AiOutboundGuard.sanitizeMessages(messages);
      final message = result.messages.single;

      expect(message['tool_call_id'], 'call_abc123');
      expect(message['name'], 'query_tasks');

      final content = message['content'] as String;
      expect(content, isNot(contains(_fakePassword)));
      final decoded = jsonDecode(content) as Map<String, Object?>;
      expect(decoded['count'], 1);
      final asset = (decoded['assets'] as List).single as Map<String, Object?>;
      expect(asset['asset_id'], 'asset-9');
      expect(asset['ip'], '10.0.0.12');
      expect(asset['password'], AiOutboundGuard.redacted);
    });

    test('多模态分段、System Prompt 与历史消息同样被检查', () {
      final messages = <Map<String, dynamic>>[
        <String, dynamic>{
          'role': 'system',
          'content': '凭据：mfa_secret=$_fakeTotpSecret',
        },
        <String, dynamic>{
          'role': 'user',
          'content': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'text',
              'text': '我的 key 是 $_fakeOpenAiKey',
            },
          ],
        },
        <String, dynamic>{
          'role': 'assistant',
          'content': '收到，password=$_fakePassword',
        },
      ];

      final result = AiOutboundGuard.sanitizeMessages(
        messages,
        // 历史与 system 只脱敏不阻断，这里用 businessData 语义模拟同等行为。
        userOrigin: AiOutboundOrigin.businessData,
      );
      final encoded = jsonEncode(result.messages);

      expect(encoded, isNot(contains(_fakeTotpSecret)));
      expect(encoded, isNot(contains(_fakeOpenAiKey)));
      expect(encoded, isNot(contains(_fakePassword)));
      // 分段类型等协议字段保留。
      final parts =
          (result.messages[1]['content'] as List).single
              as Map<String, dynamic>;
      expect(parts['type'], 'text');
    });

    test('用户输入命中凭证时阻止发送（不可静默脱敏）', () {
      final result = AiOutboundGuard.sanitizeMessages(<Map<String, dynamic>>[
        <String, dynamic>{'role': 'user', 'content': 'key=$_fakeOpenAiKey'},
      ]);
      expect(result.findings.any((item) => item.blocking), isTrue);
    });

    test('工具定义只脱敏描述，schema 结构保持完整', () {
      final tools = <Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'function',
          'function': <String, dynamic>{
            'name': 'query_tasks',
            'description': '查询任务，示例 key=$_fakeOpenAiKey',
            'parameters': <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                // 参数名是 schema 标识，不能被当成凭证值清空。
                'api_key': <String, Object?>{'type': 'string'},
              },
            },
          },
        },
      ];

      final safe = AiOutboundGuard.sanitizeToolSchemas(tools);
      final function = safe!.single['function'] as Map<String, dynamic>;
      expect(function['name'], 'query_tasks');
      expect(function['description'], isNot(contains(_fakeOpenAiKey)));
      final properties = (function['parameters'] as Map)['properties'] as Map;
      expect((properties['api_key'] as Map)['type'], 'string');
    });
  });

  group('R02 字段名脱敏', () {
    test('嵌套 Map/List 中的 password、secret、client_secret 整体替换', () {
      final raw = jsonEncode(<String, Object?>{
        'outer': <String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'password': _fakePassword,
              'client_secret': 'client-secret-value-1234',
              'nested': <String, Object?>{'totp_secret': _fakeTotpSecret},
            },
          ],
        },
      });

      final sanitized = AiOutboundGuard.sanitizeJsonString(raw);
      expect(sanitized, isNot(contains(_fakePassword)));
      expect(sanitized, isNot(contains('client-secret-value-1234')));
      expect(sanitized, isNot(contains(_fakeTotpSecret)));

      final decoded = jsonDecode(sanitized) as Map<String, Object?>;
      final outer = decoded['outer'] as Map<String, Object?>;
      final item = (outer['items'] as List).single as Map<String, Object?>;
      expect(item['password'], AiOutboundGuard.redacted);
      expect(
        (item['nested'] as Map<String, Object?>)['totp_secret'],
        AiOutboundGuard.redacted,
      );
    });

    test('不误伤任务 ID、实例 ID、IP 与普通数字', () {
      final raw = jsonEncode(<String, Object?>{
        'task_id': 'b1c2d3',
        'instance_id': 'i9x8y7',
        'ip_address': '192.168.1.20',
        'port': 8443,
        'sort_order': 12,
        'token_count': 2048,
        'icon_key': 'server',
      });
      final sanitized = AiOutboundGuard.sanitizeJsonString(raw);
      final decoded = jsonDecode(sanitized) as Map<String, Object?>;
      expect(decoded['task_id'], 'b1c2d3');
      expect(decoded['instance_id'], 'i9x8y7');
      expect(decoded['ip_address'], '192.168.1.20');
      expect(decoded['port'], 8443);
      expect(decoded['sort_order'], 12);
      expect(decoded['token_count'], 2048);
      expect(decoded['icon_key'], 'server');
    });

    test('字段值本身是 JSON 文本时递归处理', () {
      final inner = jsonEncode(<String, Object?>{
        'refresh_token': 'rt-1234567890',
      });
      final raw = jsonEncode(<String, Object?>{'payload': inner});
      final sanitized = AiOutboundGuard.sanitizeJsonString(raw);
      expect(sanitized, isNot(contains('rt-1234567890')));
      // 外层仍是合法 JSON。
      final decoded = jsonDecode(sanitized) as Map<String, Object?>;
      expect(decoded['payload'], isA<String>());
    });

    test('无法解析为 JSON 的文本退回纯文本检查而不是原样保留', () {
      final sanitized = AiOutboundGuard.sanitizeJsonString(
        'password=$_fakePassword 请勿外传',
      );
      expect(sanitized, isNot(contains(_fakePassword)));
    });
  });

  group('最终 HTTP 请求', () {
    test('实际发送的请求体中不含合成凭证', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await client.complete(
        config: const AiConfig(streamEnabled: false),
        apiKey: 'sk-header-only',
        messages: <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'system',
            'content': '系统提示 mfa_secret=$_fakeTotpSecret',
          },
          <String, dynamic>{
            'role': 'assistant',
            'content': null,
            'tool_calls': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'call_1',
                'type': 'function',
                'function': <String, dynamic>{
                  'name': 'query_tasks',
                  'arguments': jsonEncode(<String, Object?>{
                    'client_secret': 'secret-value-should-vanish',
                  }),
                },
              },
            ],
          },
          <String, dynamic>{
            'role': 'tool',
            'tool_call_id': 'call_1',
            'name': 'query_tasks',
            'content': jsonEncode(<String, Object?>{'password': _fakePassword}),
          },
        ],
        userRoleOrigin: AiOutboundOrigin.businessData,
      );

      final body = jsonEncode(adapter.lastBody);
      expect(body, isNot(contains(_fakeTotpSecret)));
      expect(body, isNot(contains('secret-value-should-vanish')));
      expect(body, isNot(contains(_fakePassword)));
      // API Key 只出现在 Authorization 头，不进消息正文。
      expect(body, isNot(contains('sk-header-only')));
      expect(adapter.lastHeaders?['Authorization'], 'Bearer sk-header-only');
      // 配对关系保持完整。
      expect(body, contains('call_1'));
      expect(body, contains('query_tasks'));
    });

    test('用户输入含凭证时请求根本不会发出', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await expectLater(
        client.complete(
          config: const AiConfig(streamEnabled: false),
          apiKey: 'sk-header-only',
          messages: <Map<String, dynamic>>[
            <String, dynamic>{'role': 'user', 'content': 'key=$_fakeOpenAiKey'},
          ],
        ),
        throwsA(isA<AppException>()),
      );
      expect(adapter.lastBody, isNull, reason: '被阻止的请求不应触达网络层');
    });
  });
}
