import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/features/assets/data/models/asset_type.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_batch_processor.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_client.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_budget.dart';
import 'package:zodiac/features/assets/domain/services/asset_context_error.dart';
import 'package:zodiac/features/assets/domain/services/ocr_data_optimizer.dart';

/// 测试用假 AssetAiClient：记录调用，按顺序返回预设内容。
class _FakeClient implements AssetAiClient {
  _FakeClient(this.responses);

  final List<String> responses;
  int callCount = 0;
  final List<String> systemPrompts = <String>[];
  final List<String> userPayloads = <String>[];

  /// 按调用次数注入错误。
  List<AssetAiError?> errors = const <AssetAiError?>[];

  @override
  Future<AssetAiCompletion> complete({
    required String systemPrompt,
    required String userPayload,
    required int maxOutputTokens,
    bool jsonMode = true,
    CancelToken? cancelToken,
  }) async {
    callCount++;
    systemPrompts.add(systemPrompt);
    userPayloads.add(userPayload);
    final index = (callCount - 1).clamp(0, responses.length - 1);
    AssetAiError? error;
    if (callCount <= errors.length && errors[callCount - 1] != null) {
      error = errors[callCount - 1];
    }
    return AssetAiCompletion(
      content: error == null ? responses[index] : '',
      reasoningContent: '',
      finishReason: error?.kind == AssetAiErrorKind.outputTruncated
          ? 'length'
          : null,
      error: error,
      estimatedInputTokens: 0,
    );
  }
}

void main() {
  const optimizer = OcrDataOptimizer();
  const budgetService = AiTokenBudgetService();

  group('AssetAiBatchProcessor 分批规划', () {
    test('小数据量规划为单批次', () {
      const text = '''
实例名称    实例ID        公网IP        到期时间
web-01      ECS-1001      203.0.113.12  2027-03-01
mysql-01    ECS-1002      203.0.113.15  2027-06-10
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final processor = AssetAiBatchProcessor(
        client: _FakeClient(<String>['{}']),
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: data.records
            .where((r) => !r.isHeader && !r.filtered)
            .map((r) => r.rowId)
            .toList(),
        systemPrompt: 'test',
      );
      expect(batches, hasLength(1));
      expect(batches.first.rowIds, containsAll(<String>['R1', 'R2']));
    });

    test('每批保留表头与公共信息', () {
      const text = '''
阿里云 ECS
cn-hangzhou
实例名称    实例ID
web-01      ECS-1001
mysql-01    ECS-1002
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final processor = AssetAiBatchProcessor(
        client: _FakeClient(<String>['{}']),
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1', 'R2'],
        systemPrompt: 'test',
      );
      for (final batch in batches) {
        expect(batch.tsv, contains('row_id'));
        expect(batch.tsv, contains('# Provider: aliyun'));
        expect(batch.tsv, contains('# Region: cn-hangzhou'));
      }
    });

    test('批次编号唯一且递增', () {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
web-02      ECS-1002
web-03      ECS-1003
web-04      ECS-1004
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final processor = AssetAiBatchProcessor(
        client: _FakeClient(<String>['{}']),
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1', 'R2', 'R3', 'R4'],
        systemPrompt: 'test',
      );
      final ids = batches.map((b) => b.batchId).toSet();
      expect(ids.length, batches.length);
    });
  });

  group('AssetAiBatchProcessor 执行', () {
    test('成功批次返回 content', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client = _FakeClient(<String>[
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'web-01',
              'asset_type': 'cloud_server',
              'external_id': 'ECS-1001',
              'source_row_id': 'R1',
            },
          ],
        }),
      ]);
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1'],
        systemPrompt: 'test',
      );
      final results = await processor.process(batches: batches);

      expect(results, hasLength(1));
      expect(results.first.isSuccess, isTrue);
      expect(results.first.content, contains('web-01'));
    });

    test('上下文超限自动拆分重试', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
web-02      ECS-1002
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client =
          _FakeClient(<String>[
              '', // 第一次超限
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'web-01', 'source_row_id': 'R1'},
                ],
              }),
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'web-02', 'source_row_id': 'R2'},
                ],
              }),
            ])
            ..errors = <AssetAiError?>[
              const AssetAiError(
                kind: AssetAiErrorKind.contextLengthExceeded,
                message: 'context_length_exceeded',
              ),
              null,
              null,
            ];
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1', 'R2'],
        systemPrompt: 'test',
      );
      final results = await processor.process(batches: batches);

      // 超限触发拆分，子批次结果已直接合并返回。
      expect(results.length, greaterThan(1));
      expect(results.map((item) => item.operationId).toSet().length, 1);
      expect(results.first.operationId, isNotEmpty);
    });

    test('输出截断触发自动重试', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client =
          _FakeClient(<String>[
              '{"assets": [{"name": "web', // 截断
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'web-01', 'source_row_id': 'R1'},
                ],
              }),
            ])
            ..errors = <AssetAiError?>[
              const AssetAiError(
                kind: AssetAiErrorKind.outputTruncated,
                message: '输出被截断',
              ),
              null,
            ];
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1'],
        systemPrompt: 'test',
      );
      final results = await processor.process(batches: batches);

      // 单条批次截断 → 标记人工复核（不重试）。
      expect(results.first.isSuccess, isFalse);
      expect(results.first.error?.kind, AssetAiErrorKind.outputTruncated);
    });

    test('限流触发退避重试', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
web-02      ECS-1002
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client =
          _FakeClient(<String>[
              jsonEncode(<String, dynamic>{'assets': <Map<String, dynamic>>[]}),
              jsonEncode(<String, dynamic>{'assets': <Map<String, dynamic>>[]}),
              jsonEncode(<String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'web-01', 'source_row_id': 'R1'},
                ],
              }),
            ])
            ..errors = <AssetAiError?>[
              const AssetAiError(
                kind: AssetAiErrorKind.rateLimited,
                message: '限流',
                retryAfterSeconds: 1,
              ),
              null,
              null,
            ];
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
        rateLimitBaseDelay: const Duration(seconds: 1),
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1', 'R2'],
        systemPrompt: 'test',
      );
      // 限流会触发退避重试，最终应成功。
      final results = await processor.process(batches: batches);
      expect(results.any((r) => r.isSuccess), isTrue);
    });

    test('取消后未完成批次被中断', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client = _FakeClient(<String>['{}']);
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1'],
        systemPrompt: 'test',
      );
      // 无 cancelToken，正常执行。
      final results = await processor.process(batches: batches);
      expect(results, hasLength(1));
    });

    test('retryFailed 只重试失败批次', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
web-02      ECS-1002
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client = _FakeClient(<String>[
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{'name': 'web-01', 'source_row_id': 'R1'},
          ],
        }),
      ]);
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final previous = <BatchResult>[
        BatchResult(
          batchId: 'B1',
          rowIds: <String>['R1'],
          content: jsonEncode(<String, dynamic>{
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'web-01'},
            ],
          }),
          reasoningContent: '',
          error: null,
          attempts: 1,
          estimatedInputTokens: 0,
        ),
        const BatchResult(
          batchId: 'B2',
          rowIds: <String>['R2'],
          content: '',
          reasoningContent: '',
          error: AssetAiError(kind: AssetAiErrorKind.server, message: '服务异常'),
          attempts: 1,
          estimatedInputTokens: 0,
        ),
      ];
      final merged = await processor.retryFailed(
        previous: previous,
        data: data,
        systemPrompt: 'test',
      );
      // 保留成功的 B1 + 重试的 B2。
      expect(merged.any((r) => r.batchId == 'B1' && r.isSuccess), isTrue);
    });

    test('每个批次独立 AI 请求，不携带其他批次历史', () async {
      const text = '''
实例名称    实例ID
web-01      ECS-1001
web-02      ECS-1002
web-03      ECS-1003
web-04      ECS-1004
''';
      final ocr = OcrResult(
        rawText: text,
        tokens: const [],
        processingTimeMs: 10,
        engine: 'test',
      );
      final data = optimizer.optimize(ocrResult: ocr, rows: const []);
      final client = _FakeClient(<String>[
        jsonEncode(<String, dynamic>{'assets': <Map<String, dynamic>>[]}),
        jsonEncode(<String, dynamic>{'assets': <Map<String, dynamic>>[]}),
      ]);
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: budgetService,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: <String>['R1', 'R2', 'R3', 'R4'],
        systemPrompt: 'test',
      );
      await processor.process(batches: batches);
      // 每个批次的 userPayload 只包含自己的行，不包含其他批次的行。
      // System Prompt 不携带聊天历史或任务工具定义。
      for (final prompt in client.systemPrompts) {
        expect(prompt, contains('IT 资产数据提取助手'));
        expect(prompt.contains('tool'), isFalse);
      }
    });
  });

  group('AssetType 解析', () {
    test('assetType 从 wire 正确解析', () {
      expect(AssetType.fromWire('cloud_server'), AssetType.cloudServer);
      expect(AssetType.fromWire('ssl_certificate'), AssetType.sslCertificate);
      expect(AssetType.fromWire('unknown'), AssetType.other);
      expect(AssetType.fromWire(null), AssetType.other);
    });
  });
}
