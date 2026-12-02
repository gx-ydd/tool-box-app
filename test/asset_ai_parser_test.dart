import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/core/utils/ocr_layout_parser.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_parser.dart';

import 'helpers/asset_test_env.dart';

const String _ocrText = '''
实例名称    实例ID        公网IP        到期时间
prod-web-01 i-bp1abc001  203.0.113.12  2027-03-01
prod-mysql  i-bp1abc002  203.0.113.15  2027-06-10
''';

OcrResult _ocr([String text = _ocrText]) {
  return OcrResult(
    rawText: text,
    tokens: const [],
    processingTimeMs: 12,
    engine: 'mlst_test',
  );
}

AssetAiParser _parserWith(FakeAiTextClient client) {
  return AssetAiParser(
    aiClient: client,
    clock: () => DateTime(2026, 12, 2, 10),
  );
}

void main() {
  test('解析 AI 返回的资产并保留字段', () async {
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'provider': 'aliyun',
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'prod-web-01',
            'asset_type': 'cloud_server',
            'external_id': 'i-bp1abc001',
            'region': 'cn-hangzhou',
            'public_ip': '203.0.113.12',
            'expires_at': '2027-03-01',
            'attributes': <String, dynamic>{'cpu': '2核'},
          },
          <String, dynamic>{
            'name': 'prod-mysql',
            'asset_type': 'cloud_server',
            'external_id': 'i-bp1abc002',
            'public_ip': '203.0.113.15',
            'expires_at': '2027-06-10',
          },
        ],
      }),
    );

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

    expect(result.drafts, hasLength(2));
    final first = result.drafts.first;
    expect(first.name, 'prod-web-01');
    expect(first.assetType, AssetType.cloudServer);
    expect(first.provider, 'aliyun', reason: '顶层 provider 应回填到每条资产');
    expect(first.expiresAt, DateTime(2027, 3, 1));
    expect(first.attributes['cpu'], '2核');
    expect(first.warnings, isEmpty);
    expect(client.lastSystemPrompt, contains('IT 资产信息提取助手'));
    expect(client.lastUserPrompt, contains('rule_hints'));
  });

  test('AI 虚构的实例 ID 与到期时间被标记为待复核', () async {
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'prod-web-01',
            'asset_type': 'cloud_server',
            'external_id': 'i-fake99999',
            'public_ip': '203.0.113.99',
            'expires_at': '2028-01-01',
          },
        ],
      }),
    );

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

    final draft = result.drafts.single;
    expect(draft.warnings.length, greaterThanOrEqualTo(3));
    expect(draft.warnings.any((item) => item.contains('实例 ID')), isTrue);
    expect(draft.warnings.any((item) => item.contains('公网 IP')), isTrue);
    expect(draft.warnings.any((item) => item.contains('到期时间')), isTrue);
    expect(draft.needsReview, isTrue);
  });

  test('兼容 Markdown 代码块包裹的 JSON', () async {
    final client = FakeAiTextClient('''
以下是识别结果：
```json
{"assets": [{"name": "prod-web-01", "asset_type": "cloud_server", "external_id": "i-bp1abc001", "expires_at": "2027-03-01"}]}
```
''');

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

    expect(result.drafts, hasLength(1));
    expect(result.drafts.single.externalId, 'i-bp1abc001');
  });

  test('非法 JSON 返回可展示的服务错误', () async {
    final client = FakeAiTextClient('抱歉，我无法识别这张图片。');

    await expectLater(
      _parserWith(client).parse(ocrResult: _ocr(), rows: const <OcrRow>[]),
      throwsA(
        isA<AppException>().having(
          (error) => error.type,
          'type',
          AppErrorType.server,
        ),
      ),
    );
  });

  test('资产为空时提示重新识别', () async {
    final client = FakeAiTextClient('{"assets": []}');

    await expectLater(
      _parserWith(client).parse(ocrResult: _ocr(), rows: const <OcrRow>[]),
      throwsA(
        isA<AppException>().having(
          (error) => error.message,
          'message',
          contains('未能从识别文本中提取到资产'),
        ),
      ),
    );
  });

  test('超过单次识别上限直接拒绝', () async {
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'assets': List<Map<String, dynamic>>.generate(
          101,
          (index) => <String, dynamic>{
            'name': 'server-$index',
            'asset_type': 'cloud_server',
          },
        ),
      }),
    );

    await expectLater(
      _parserWith(client).parse(ocrResult: _ocr(), rows: const <OcrRow>[]),
      throwsA(
        isA<AppException>().having(
          (error) => error.type,
          'type',
          AppErrorType.validation,
        ),
      ),
    );
  });

  test('无法解析的到期时间置空并给出警告，不伪造日期', () async {
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'prod-web-01',
            'asset_type': 'cloud_server',
            'external_id': 'i-bp1abc001',
            'expires_at': '下个月',
          },
        ],
      }),
    );

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

    final draft = result.drafts.single;
    expect(draft.expiresAt, isNull);
    expect(draft.warnings.any((item) => item.contains('无法解析')), isTrue);
  });

  test('未知资产类型回退为其他并提示', () async {
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{'name': '神秘设备', 'asset_type': 'k8s_cluster'},
        ],
      }),
    );

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

    final draft = result.drafts.single;
    expect(draft.assetType, AssetType.other);
    expect(draft.warnings.any((item) => item.contains('未识别的资产类型')), isTrue);
  });

  test('识别文本过长时截断并提示', () async {
    final longText = 'A' * 13000;
    final client = FakeAiTextClient(
      jsonEncode(<String, dynamic>{
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'A', 'asset_type': 'other'},
        ],
      }),
    );

    final result = await _parserWith(
      client,
    ).parse(ocrResult: _ocr(longText), rows: const <OcrRow>[]);

    expect(result.truncated, isTrue);
    expect(result.warnings.any((item) => item.contains('仅发送前')), isTrue);
  });
}
