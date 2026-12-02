import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/core/utils/ocr_layout_parser.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_parser.dart';
import 'package:zodiac/features/assets/domain/services/asset_context_error.dart';

import 'helpers/asset_test_env.dart';

/// 测试用 OCR 文本：表头 + 2 行资产。
///
/// 刻意使用 `ECS-1001` 而非 `i-bp1xxx`，让本地 AliyunEcsParser 跳过这些行
/// （实例 ID 正则只匹配 `i-xxx`），全部送 AI，便于验证 AI 解析逻辑。
const String _ocrText = '''
实例名称    实例ID        公网IP        到期时间
prod-web-01 ECS-1001      203.0.113.12  2027-03-01
prod-mysql  ECS-1002      203.0.113.15  2027-06-10
''';

OcrResult _ocr([String text = _ocrText]) {
  return OcrResult(
    rawText: text,
    tokens: const [],
    processingTimeMs: 12,
    engine: 'mlst_test',
  );
}

AssetAiParser _parserWith(FakeAssetAiClient client) {
  return AssetAiParser(aiClient: client);
}

void main() {
  group('AssetAiParser V2', () {
    test('解析 AI 返回的资产并保留字段', () async {
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'provider': 'aliyun',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'public_ip': '203.0.113.12',
              'expires_at': '2027-03-01',
              'source_row_id': 'R1',
            },
            <String, dynamic>{
              'name': 'prod-mysql',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1002',
              'public_ip': '203.0.113.15',
              'expires_at': '2027-06-10',
              'source_row_id': 'R2',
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
      expect(first.provider, 'aliyun');
      expect(first.expiresAt, DateTime(2027, 3, 1));
      expect(client.lastSystemPrompt, contains('IT 资产数据提取助手'));
      // V2 用户消息是 TSV，不再包含 rule_hints / raw_text 等 JSON 字段。
      expect(client.lastUserPayload, contains('row_id'));
      expect(client.lastUserPayload, contains('prod-web-01'));
    });

    test('AI 虚构的实例 ID 与到期时间被标记为待复核', () async {
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'i-fake99999',
              'public_ip': '203.0.113.99',
              'expires_at': '2028-01-01',
              'source_row_id': 'R1',
            },
          ],
        }),
      );

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      // AI 返回 1 条，本地未解析，合并后应至少有 1 条草稿。
      expect(result.drafts, isNotEmpty);
      final draft = result.drafts.first;
      expect(draft.warnings.length, greaterThanOrEqualTo(2));
      expect(draft.warnings.any((item) => item.contains('实例 ID')), isTrue);
      expect(draft.warnings.any((item) => item.contains('到期时间')), isTrue);
      expect(draft.needsReview, isTrue);
    });

    test('兼容 Markdown 代码块包裹的 JSON', () async {
      final client = FakeAssetAiClient('''
以下是识别结果：
```json
{"assets": [{"name": "prod-web-01", "asset_type": "cloud_server", "external_id": "ECS-1001", "expires_at": "2027-03-01", "source_row_id": "R1"}]}
```
''');

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(result.drafts, hasLength(1));
      expect(result.drafts.single.externalId, 'ECS-1001');
    });

    test('资产为空时提示重新识别', () async {
      final client = FakeAssetAiClient('{"assets": []}');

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

    test('无法解析的到期时间置空并给出警告，不伪造日期', () async {
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'expires_at': '下个月',
              'source_row_id': 'R1',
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
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': '神秘设备',
              'asset_type': 'k8s_cluster',
              'source_row_id': 'R1',
            },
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

    test('请求使用 JSON 输出模式与精简系统提示词', () async {
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'other',
              'source_row_id': 'R1',
            },
          ],
        }),
      );

      await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(client.lastJsonMode, isTrue);
      // 精简提示词不再包含完整字段说明，但包含核心约束。
      expect(client.lastSystemPrompt, contains('source_row_id'));
      expect(client.lastSystemPrompt, contains('禁止虚构'));
    });

    test('AI 返回非 JSON 时自动修复一次', () async {
      final client = FakeAssetAiClient.sequence(<String>[
        '我识别到了以下资产：\n1. prod-web-01，到期 2027-03-01',
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'expires_at': '2027-03-01',
              'source_row_id': 'R1',
            },
          ],
        }),
      ]);

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(client.callCount, greaterThanOrEqualTo(2));
      expect(result.drafts, hasLength(1));
    });

    test('容忍 JSON 中的行尾多余逗号', () async {
      final client = FakeAssetAiClient('''
{
  "assets": [
    {
      "name": "prod-web-01",
      "asset_type": "cloud_server",
      "external_id": "ECS-1001",
      "expires_at": "2027-03-01",
      "source_row_id": "R1",
    },
  ],
}
''');

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(result.drafts, hasLength(1));
      expect(result.drafts.single.expiresAt, DateTime(2027, 3, 1));
    });

    test('正文为空、推理内容包含完整 JSON 时尽量恢复', () async {
      final client = FakeAssetAiClient('')
        ..reasoningContent = jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'expires_at': '2027-03-01',
              'source_row_id': 'R1',
            },
          ],
        });

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(result.drafts, hasLength(1));
    });

    test('统计指标包含压缩比与批次信息', () async {
      final client = FakeAssetAiClient(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'prod-web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'expires_at': '2027-03-01',
              'source_row_id': 'R1',
            },
          ],
        }),
      );

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      final stats = result.statistics;
      expect(stats, isNotNull);
      expect(stats!.rawOcrChars, greaterThan(0));
      expect(stats.optimizedChars, greaterThan(0));
      // 压缩比 = 优化后 / 原始；短文本因加入表头与 row_id 可能略大于 1，
      // 大文本场景才会显著小于 1。这里只验证为有效正值。
      expect(stats.compressionRatio, greaterThan(0));
      expect(stats.batchCount, greaterThanOrEqualTo(1));
      expect(stats.completedBatches, greaterThanOrEqualTo(1));
      expect(stats.failedBatches, 0);
    });

    test('输出被截断时自动缩小批次重试而非直接报错', () async {
      // 第一次返回截断错误，第二次返回正常 JSON。
      final client =
          FakeAssetAiClient.sequence(<String>[
              '{"assets": [{"name": "prod-web-01"',
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'prod-web-01',
                    'asset_type': 'cloud_server',
                    'external_id': 'ECS-1001',
                    'expires_at': '2027-03-01',
                    'source_row_id': 'R1',
                  },
                ],
              }),
            ])
            ..errorSequence = <AssetAiError?>[
              const AssetAiError(
                kind: AssetAiErrorKind.outputTruncated,
                message: '输出被截断',
              ),
              null,
            ];

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      // 截断触发自动重试，最终应成功解析。
      expect(result.drafts, hasLength(1));
    });

    test('上下文超限时自动拆分批次', () async {
      // 第一次返回上下文超限，触发拆分；拆分后子批次返回正常 JSON。
      final client =
          FakeAssetAiClient.sequence(<String>[
              '', // 第一次：超限，返回空内容
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'prod-web-01',
                    'asset_type': 'cloud_server',
                    'external_id': 'ECS-1001',
                    'expires_at': '2027-03-01',
                    'source_row_id': 'R1',
                  },
                ],
              }),
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'prod-mysql',
                    'asset_type': 'cloud_server',
                    'external_id': 'ECS-1002',
                    'expires_at': '2027-06-10',
                    'source_row_id': 'R2',
                  },
                ],
              }),
            ])
            ..errorSequence = <AssetAiError?>[
              const AssetAiError(
                kind: AssetAiErrorKind.contextLengthExceeded,
                message: 'context_length_exceeded',
              ),
              null,
              null,
            ];

      final result = await _parserWith(
        client,
      ).parse(ocrResult: _ocr(), rows: const <OcrRow>[]);

      expect(result.drafts, hasLength(2));
    });

    test('识别文本为空时拒绝分析', () async {
      final client = FakeAssetAiClient('{"assets": []}');

      await expectLater(
        _parserWith(client).parse(ocrResult: _ocr(''), rows: const <OcrRow>[]),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.validation,
          ),
        ),
      );
    });
  });
}
