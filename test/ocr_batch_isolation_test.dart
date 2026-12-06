import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/models/ocr_result.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_batch_processor.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_budget.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_client.dart';
import 'package:zodiac/features/assets/domain/services/asset_context_error.dart';
import 'package:zodiac/features/assets/domain/services/ocr_data_optimizer.dart';

/// 按回调生成结果的并发安全假客户端。
class _CallbackClient implements AssetAiClient {
  _CallbackClient(this.handler);

  final Future<AssetAiCompletion> Function(String userPayload, int call)
  handler;

  int calls = 0;
  final List<String> payloads = <String>[];

  @override
  Future<AssetAiCompletion> complete({
    required String systemPrompt,
    required String userPayload,
    required int maxOutputTokens,
    bool jsonMode = true,
    CancelToken? cancelToken,
  }) async {
    calls++;
    payloads.add(userPayload);
    return handler(userPayload, calls);
  }
}

/// 从批次 TSV 中提取数据行编号。
List<String> _rowIdsOf(String payload) {
  return payload
      .split('\n')
      .where((line) => line.trim().isNotEmpty && !line.startsWith('#'))
      .where((line) => !line.startsWith('row_id'))
      .map((line) => line.split('\t').first)
      .toList(growable: false);
}

/// 成功结果：名称取自该行第一个单元格，便于证明结果来自哪条输入。
AssetAiCompletion _successEcho(String payload) {
  final ids = _rowIdsOf(payload);
  final rowId = ids.isEmpty ? 'unknown' : ids.first;
  final line = payload
      .split('\n')
      .firstWhere(
        (item) => item.startsWith('$rowId\t'),
        orElse: () => '$rowId\t',
      );
  final cells = line.split('\t');
  final name = cells.length > 1 && cells[1].isNotEmpty ? cells[1] : rowId;
  return AssetAiCompletion(
    content: jsonEncode(<String, dynamic>{
      'assets': <Map<String, dynamic>>[
        <String, dynamic>{'name': name, 'source_row_id': rowId},
      ],
    }),
    reasoningContent: '',
    finishReason: null,
    error: null,
    estimatedInputTokens: 10,
  );
}

AssetAiCompletion _contextError() {
  return const AssetAiCompletion(
    content: '',
    reasoningContent: '',
    finishReason: null,
    error: AssetAiError(
      kind: AssetAiErrorKind.contextLengthExceeded,
      message: 'context_length_exceeded',
    ),
    estimatedInputTokens: 0,
  );
}

void main() {
  const optimizer = OcrDataOptimizer();
  const generousBudget = AiTokenBudgetService();
  const smallBudget = AiTokenBudgetService(
    config: AiBudgetConfig(maxInputTokens: 6000, assetBatchMaxSize: 2),
  );

  /// 生成 header + [count] 条数据行的 OCR 结果。
  ///
  /// [prefix] 写入资产名称，用于在并发场景下区分不同识别请求的返回内容。
  OptimizedOcrData buildData(int count, {String prefix = 'web'}) {
    final header = '实例名称\t实例ID\t公网IP';
    final rows = <String>[];
    for (var i = 1; i <= count; i++) {
      rows.add('$prefix-$i\tECS-$i\t10.0.0.$i');
    }
    final text = <String>[header, ...rows].join('\n');
    final ocr = OcrResult(
      rawText: text,
      tokens: const [],
      processingTimeMs: 10,
      engine: 'test',
    );
    return optimizer.optimize(ocrResult: ocr, rows: const []);
  }

  /// 真实候选行编号（表头行与过滤行除外）。
  List<String> dataIds(OptimizedOcrData data) {
    return data.records
        .where((item) => !item.isHeader && !item.filtered)
        .map((item) => item.rowId)
        .toList(growable: false);
  }

  group('分批状态隔离', () {
    test('多批次串联：结果覆盖全部来源行，无重复无遗漏', () async {
      final data = buildData(6);
      final ids = dataIds(data);
      expect(ids.length, 6);
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async => _successEcho(payload)),
        budgetService: smallBudget,
        maxConcurrency: 1,
      );
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: ids,
        systemPrompt: 'system',
      );
      expect(batches.length, greaterThan(1));

      final results = await processor.process(batches: batches);
      final allRowIds = results.expand((item) => item.rowIds).toList();
      expect(allRowIds.toSet(), ids.toSet());
      expect(allRowIds.length, allRowIds.toSet().length, reason: '不应出现重复行');
      expect(
        results.map((item) => item.operationId).toSet().length,
        1,
        reason: '同一次识别的所有批次共享 operationId',
      );
    });

    test('每个批次表头独立成行，首条资产不丢失', () async {
      final client = _CallbackClient(
        (payload, call) async => _successEcho(payload),
      );
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: smallBudget,
        maxConcurrency: 1,
      );
      final data = buildData(6);
      final ids = dataIds(data);
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: ids,
        systemPrompt: 'system',
      );
      await processor.process(batches: batches);

      // 回归：早期实现把首条数据拼在表头行末尾，导致 row_id 丢失。
      for (final payload in client.payloads) {
        final lines = payload.split('\n');
        final headerLines = lines
            .where((line) => line.startsWith('row_id'))
            .toList(growable: false);
        expect(headerLines, hasLength(1), reason: '批次必须包含且仅包含一个表头行');
        // 表头列数必须等于 1(来源编号) + 数据列数；若首条数据被拼进来会多出列。
        expect(
          headerLines.first.split('\t').length,
          1 + data.header.length,
          reason: '表头行不得被首条数据污染：${headerLines.first}',
        );
        // 每一条数据行都必须以来源行编号开头且编号唯一。
        final dataLines = lines
            .where((line) => line.trim().isNotEmpty)
            .where(
              (line) => !line.startsWith('#') && !line.startsWith('row_id'),
            );
        final rowIds = dataLines
            .map((line) => line.split('\t').first)
            .toList(growable: false);
        expect(rowIds.length, dataLines.length);
        expect(rowIds.toSet().length, rowIds.length);
        for (final rowId in rowIds) {
          expect(ids, contains(rowId));
        }
      }
      // 全部来源行至少出现一次。
      final covered = client.payloads.expand(_rowIdsOf).toSet();
      expect(covered.containsAll(ids), isTrue);
    });

    test('两次独立识别并发：结果互不污染', () async {
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async {
          final ids = _rowIdsOf(payload);
          // 多于一行就模拟上下文超限，强制拆分到单行以制造交错执行。
          if (ids.length > 1) return _contextError();
          return _successEcho(payload);
        }),
        budgetService: generousBudget,
        maxConcurrency: 2,
      );

      final dataA = buildData(2, prefix: 'alpha');
      final dataB = buildData(2, prefix: 'beta');
      final batchesA = processor.planBatches(
        data: dataA,
        uncertainRowIds: dataIds(dataA),
        systemPrompt: 'system',
      );
      final batchesB = processor.planBatches(
        data: dataB,
        uncertainRowIds: dataIds(dataB),
        systemPrompt: 'system',
      );

      final results = await Future.wait(<Future<List<BatchResult>>>[
        processor.process(batches: batchesA, operationId: 'op-A'),
        processor.process(batches: batchesB, operationId: 'op-B'),
      ]);
      final resultsA = results[0];
      final resultsB = results[1];

      expect(resultsA, isNotEmpty);
      expect(resultsB, isNotEmpty);
      expect(
        resultsA.every((item) => item.content.contains('alpha-')),
        isTrue,
        reason: '第一次识别不得拿到第二次识别的结果',
      );
      expect(
        resultsB.every((item) => item.content.contains('beta-')),
        isTrue,
        reason: '第二次识别不得拿到第一次识别的结果',
      );
      expect(resultsA.every((item) => item.operationId == 'op-A'), isTrue);
      expect(resultsB.every((item) => item.operationId == 'op-B'), isTrue);
    });

    test('多层递归拆分：逐层展开为单行结果', () async {
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async {
          final ids = _rowIdsOf(payload);
          if (ids.length > 1) return _contextError();
          return _successEcho(payload);
        }),
        budgetService: generousBudget,
        maxConcurrency: 1,
      );
      final data = buildData(6);
      final ids = dataIds(data);
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: ids,
        systemPrompt: 'system',
      );
      expect(batches.length, 1);

      final results = await processor.process(batches: batches);
      expect(results.length, ids.length, reason: '每一行都应有独立结果');
      expect(
        results.expand((item) => item.rowIds).toList()..sort(),
        ids.toList()..sort(),
      );
      for (final result in results) {
        expect(result.isSuccess, isTrue);
        expect(
          result.content,
          contains(result.rowIds.first),
          reason: '结果必须对应自己的来源行',
        );
      }
    });

    test('单条资产超限：标记人工复核，不继续拆分', () async {
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async => _contextError()),
        budgetService: generousBudget,
        maxSplitDepth: 3,
        maxConcurrency: 1,
      );
      final data = buildData(1);
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: dataIds(data),
        systemPrompt: 'system',
      );
      final results = await processor.process(batches: batches);
      expect(results.length, 1);
      expect(results.first.isSuccess, isFalse);
      expect(results.first.error!.message, contains('人工复核'));
    });

    test('取消后不残留结果，随后开始的识别不受影响', () async {
      final token = CancelToken();
      final client = _CallbackClient((payload, call) async {
        if (call == 1) {
          token.cancel('用户取消');
          return const AssetAiCompletion(
            content: '',
            reasoningContent: '',
            finishReason: null,
            error: AssetAiError(
              kind: AssetAiErrorKind.cancelled,
              message: '已取消',
            ),
            estimatedInputTokens: 0,
          );
        }
        return _successEcho(payload);
      });
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: smallBudget,
        maxConcurrency: 1,
      );

      final firstData = buildData(4, prefix: 'stale');
      final first = await processor.process(
        batches: processor.planBatches(
          data: firstData,
          uncertainRowIds: dataIds(firstData),
          systemPrompt: 'system',
        ),
        cancelToken: token,
        operationId: 'cancelled-run',
      );
      expect(first, isNotEmpty);
      expect(
        first.every((item) => item.operationId == 'cancelled-run'),
        isTrue,
      );

      final secondData = buildData(2, prefix: 'fresh');
      final second = await processor.process(
        batches: processor.planBatches(
          data: secondData,
          uncertainRowIds: dataIds(secondData),
          systemPrompt: 'system',
        ),
        operationId: 'second-run',
      );
      expect(second, isNotEmpty);
      expect(second.every((item) => item.operationId == 'second-run'), isTrue);
      expect(
        second.expand((item) => item.rowIds).toSet(),
        dataIds(secondData).toSet(),
      );
      expect(
        second.every((item) => item.content.contains('fresh-')),
        isTrue,
        reason: '旧识别的残留结果不得混入新识别',
      );
    });

    test('部分成功与部分失败：失败只影响所属批次', () async {
      final failingId = 'R2';
      // 每批 2 行：失败批次只包含 R1/R2，其余批次不受影响。
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async {
          final ids = _rowIdsOf(payload);
          if (ids.contains(failingId)) {
            return const AssetAiCompletion(
              content: '',
              reasoningContent: '',
              finishReason: null,
              error: AssetAiError(
                kind: AssetAiErrorKind.unauthorized,
                message: '鉴权失败',
              ),
              estimatedInputTokens: 0,
            );
          }
          return _successEcho(payload);
        }),
        budgetService: smallBudget,
        maxConcurrency: 2,
      );
      final data = buildData(6);
      final ids = dataIds(data);
      expect(ids, contains(failingId));
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: ids,
        systemPrompt: 'system',
      );
      final results = await processor.process(batches: batches);
      final succeeded = results.where((item) => item.isSuccess).toList();
      final failed = results.where((item) => !item.isSuccess).toList();
      expect(succeeded, isNotEmpty);
      expect(failed.length, 1);
      expect(failed.first.rowIds, contains(failingId));
      expect(
        succeeded.expand((item) => item.rowIds),
        isNot(contains(failingId)),
      );
    });

    test('整体请求预算耗尽时停止请求，不无限重试', () async {
      final client = _CallbackClient((payload, call) async => _contextError());
      final processor = AssetAiBatchProcessor(
        client: client,
        budgetService: generousBudget,
        maxSplitDepth: 5,
        maxTotalRequests: 3,
        maxConcurrency: 1,
      );
      final data = buildData(8);
      final results = await processor.process(
        batches: processor.planBatches(
          data: data,
          uncertainRowIds: dataIds(data),
          systemPrompt: 'system',
        ),
      );
      expect(client.calls, lessThanOrEqualTo(3));
      expect(
        results.any((item) => item.error?.message.contains('最大请求数') ?? false),
        isTrue,
      );
    });

    test('进度回调的 total 等于规划批次数，完成后 currentBatchId 为空', () async {
      final processor = AssetAiBatchProcessor(
        client: _CallbackClient((payload, call) async => _successEcho(payload)),
        budgetService: smallBudget,
        maxConcurrency: 1,
      );
      final data = buildData(6);
      final batches = processor.planBatches(
        data: data,
        uncertainRowIds: dataIds(data),
        systemPrompt: 'system',
      );
      final progress = <({int completed, int failed, int total, String? id})>[];
      await processor.process(
        batches: batches,
        onProgress:
            ({
              required int completed,
              required int failed,
              required int total,
              required String? currentBatchId,
            }) {
              progress.add((
                completed: completed,
                failed: failed,
                total: total,
                id: currentBatchId,
              ));
            },
      );
      expect(progress.first.total, batches.length);
      expect(progress.last.id, isNull);
      expect(progress.last.completed, batches.length);
      expect(progress.last.failed, 0);
    });
  });

  group('Token 预算包含 System Prompt', () {
    test('System Prompt 占用会减少单批可容纳资产数', () {
      const service = AiTokenBudgetService(
        config: AiBudgetConfig(maxInputTokens: 12000, assetBatchMaxSize: 20),
      );
      final withoutSystem = service.computeBatchSize(
        perAssetTokens: 1000,
        headerTokens: 100,
      );
      final withLargeSystem = service.computeBatchSize(
        perAssetTokens: 1000,
        headerTokens: 100,
        systemPromptTokens: 6000,
      );
      expect(withoutSystem, 11);
      expect(withLargeSystem, lessThan(withoutSystem));
    });

    test('System Prompt 占满预算时返回 0，触发单条/人工复核路径', () {
      const service = AiTokenBudgetService();
      final size = service.computeBatchSize(
        perAssetTokens: 10,
        headerTokens: 10,
        systemPromptTokens: service.batchInputBudget,
      );
      expect(size, 0);
    });

    test('预算同时受单次请求上限与上下文容量约束', () {
      const perBatchSmall = AiTokenBudgetService(
        config: AiBudgetConfig(modelContextWindow: 32000, maxInputTokens: 4000),
      );
      const contextSmall = AiTokenBudgetService(
        config: AiBudgetConfig(modelContextWindow: 8000, maxInputTokens: 7000),
      );
      expect(perBatchSmall.batchInputBudget, 4000 - 256);
      // 8000 - 4096(输出预留) - 1024(安全余量) = 2880
      expect(contextSmall.batchInputBudget, 2880);
    });
  });
}
