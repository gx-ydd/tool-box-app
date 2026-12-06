import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/ai_outbound_guard.dart';
import 'package:zodiac/core/security/sensitive_data_guard.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_config.dart';
import 'package:zodiac/features/ai_assistant/domain/openai_client.dart';

/// 仅用于测试的假凭证（不是任何真实密钥）。
const String _fakeOtpUri =
    'otpauth://totp/GitHub:ops@example.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub';
const String _fakeApiKey = 'sk-testFAKE1234567890abcdef';
const String _fakeJwt =
    'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.c2lnbmF0dXJlLXRlc3Q';
const String _fakePrivateKey = '''-----BEGIN PRIVATE KEY-----
MIIEvFAKEKEYMATERIAL1234567890
-----END PRIVATE KEY-----''';

/// 记录实际发出的请求体。
class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter();

  final List<Map<String, dynamic>> bodies = <Map<String, dynamic>>[];
  Map<String, dynamic> lastHeaders = <String, dynamic>{};

  String? headerValue(String name) {
    for (final entry in lastHeaders.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) {
        return '${entry.value}';
      }
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastHeaders = options.headers;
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
  const config = AiConfig(
    baseUrl: 'https://api.example.com',
    model: 'test-model',
    streamEnabled: false,
  );

  group('凭证识别', () {
    test('otpauth 链接被识别与移除', () {
      final result = AiOutboundGuard.inspect(
        '帮我看看这个：$_fakeOtpUri 能不能用',
        origin: AiOutboundOrigin.businessData,
      );
      expect(result.kinds, contains(SensitiveCredentialKind.otpauthUri));
      expect(result.text, isNot(contains('otpauth://')));
      expect(result.text, isNot(contains('JBSWY3DPEHPK3PXP')));
      expect(result.blocked, isFalse, reason: '业务数据只脱敏，不阻断');
    });

    test('用户输入命中明确凭证时标记为必须阻止', () {
      final result = AiOutboundGuard.inspect(
        '这是我的密钥：$_fakeOtpUri',
        origin: AiOutboundOrigin.userInput,
      );
      expect(result.blocked, isTrue);
      expect(result.blockedReason, contains('阻止发送'));
      expect(result.blockedReason, isNot(contains('JBSWY3DPEHPK3PXP')));
    });

    test('聊天历史命中凭证只脱敏，不阻断后续对话', () {
      final result = AiOutboundGuard.inspect(
        '之前给过密钥 $_fakeOtpUri',
        origin: AiOutboundOrigin.history,
      );
      expect(result.hasFindings, isTrue);
      expect(result.blocked, isFalse, reason: '历史消息阻断会让用户无法继续对话');
    });

    test('MFA 密钥字段被识别', () {
      final result = AiOutboundGuard.inspect(
        '配置：totp_secret=JBSWY3DPEHPK3PXP',
        origin: AiOutboundOrigin.userInput,
      );
      expect(result.kinds, contains(SensitiveCredentialKind.mfaSecret));
      expect(result.text, isNot(contains('JBSWY3DPEHPK3PXP')));
    });

    test('API Key / JWT / 私钥 / Authorization 头被识别', () {
      final samples = <String, SensitiveCredentialKind>{
        'key=$_fakeApiKey': SensitiveCredentialKind.apiKey,
        'token: $_fakeJwt': SensitiveCredentialKind.jwt,
        'Authorization: Bearer abcdef1234567890XYZ':
            SensitiveCredentialKind.authorizationHeader,
        _fakePrivateKey: SensitiveCredentialKind.privateKey,
      };
      samples.forEach((text, kind) {
        final result = AiOutboundGuard.inspect(
          text,
          origin: AiOutboundOrigin.businessData,
        );
        expect(result.kinds, contains(kind), reason: '未识别：$text');
        expect(result.text, isNot(contains('FAKE')));
      });
    });

    test('动态验证码只在上下文明确时遮蔽', () {
      final code = AiOutboundGuard.inspect(
        '验证码：123456',
        origin: AiOutboundOrigin.businessData,
      );
      expect(code.kinds, contains(SensitiveCredentialKind.otpCode));
      expect(code.text, isNot(contains('123456')));

      final plain = AiOutboundGuard.inspect(
        'IP 是 10.0.0.1，资产 ID 是 123456，金额 987654 元',
        origin: AiOutboundOrigin.businessData,
      );
      expect(plain.findings, isEmpty, reason: '普通数字不得被当成验证码');
      expect(plain.text, contains('10.0.0.1'));
      expect(plain.text, contains('123456'));
    });

    test('嵌套 JSON 中的凭证同样被脱敏', () {
      final raw = jsonEncode(<String, dynamic>{
        'count': 1,
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': '服务器',
            'api_key': _fakeApiKey,
            'notes': '参考 $_fakeOtpUri',
          },
        ],
      });
      final safe = AiOutboundGuard.sanitizeJsonString(raw);
      expect(safe, isNot(contains('sk-testFAKE')));
      expect(safe, isNot(contains('otpauth://')));
      final decoded = jsonDecode(safe) as Map<String, dynamic>;
      expect(decoded['count'], 1);
      expect((decoded['assets'] as List).first['name'], '服务器');
    });

    test('SensitiveDataGuard 与统一规则保持一致', () {
      expect(
        SensitiveDataGuard.containsOtpCredential(
          'otpauth://totp/x?secret=JBSWY3DPEHPK3PXP',
        ),
        isTrue,
      );
      expect(SensitiveDataGuard.containsOtpCredential('12 个待办'), isFalse);
      expect(
        SensitiveDataGuard.stripOtpCredentials(
          'link otpauth://totp/a?secret=X',
        ),
        isNot(contains('otpauth://')),
      );
    });
  });

  group('真实请求内容', () {
    test('用户输入含凭证：阻止发送，不产生网络请求', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await expectLater(
        client.complete(
          config: config,
          apiKey: 'client-side-key-only',
          messages: <Map<String, dynamic>>[
            <String, dynamic>{'role': 'user', 'content': '帮我看看 $_fakeOtpUri'},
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
      expect(adapter.bodies, isEmpty, reason: '被阻止的请求不得发出');
    });

    test('业务数据含凭证：发出脱敏后的请求，正文不含任何凭证', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await client.complete(
        config: config,
        apiKey: 'client-side-key-only',
        messages: <Map<String, dynamic>>[
          <String, dynamic>{
            'role': 'system',
            'content': '你是资产识别助手，参考 $_fakePrivateKey',
          },
          <String, dynamic>{
            'role': 'user',
            'content':
                'row_id\t名称\nR1\t服务器 key=$_fakeApiKey '
                'link=$_fakeOtpUri token=$_fakeJwt',
          },
        ],
        userRoleOrigin: AiOutboundOrigin.businessData,
      );

      expect(adapter.bodies, hasLength(1));
      final serialized = jsonEncode(adapter.bodies.first);
      expect(serialized, isNot(contains('sk-testFAKE')));
      expect(serialized, isNot(contains('otpauth://')));
      expect(serialized, isNot(contains('BEGIN PRIVATE KEY')));
      expect(serialized, isNot(contains(_fakeJwt)));
      // 业务数据本身仍然保留。
      expect(serialized, contains('服务器'));
      // 客户端 Authorization 头仍是正常的 API Key，但只存在于请求头，
      // 不属于模型消息正文。
      expect(
        adapter.headerValue('Authorization'),
        'Bearer client-side-key-only',
      );
    });

    test('工具结果按 tool 角色脱敏', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await client.complete(
        config: config,
        apiKey: 'client-side-key-only',
        messages: <Map<String, dynamic>>[
          <String, dynamic>{'role': 'user', 'content': '查一下知识库'},
          <String, dynamic>{
            'role': 'tool',
            'tool_call_id': 'call_1',
            'name': 'search_knowledge',
            'content': jsonEncode(<String, dynamic>{
              'title': '部署说明',
              'content': '使用 key=$_fakeApiKey 调用接口',
            }),
          },
        ],
      );
      final serialized = jsonEncode(adapter.bodies.single);
      expect(serialized, isNot(contains('sk-testFAKE')));
      expect(serialized, contains('部署说明'));
    });

    test('普通聊天内容不受影响', () async {
      final adapter = _CapturingAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      final client = OpenAiClient(dio: dio);

      await client.complete(
        config: config,
        apiKey: 'client-side-key-only',
        messages: <Map<String, dynamic>>[
          <String, dynamic>{'role': 'user', 'content': '明天有什么待办？IP 10.0.0.1'},
        ],
      );
      final serialized = jsonEncode(adapter.bodies.single);
      expect(serialized, contains('明天有什么待办'));
      expect(serialized, contains('10.0.0.1'));
    });
  });
}
