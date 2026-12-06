import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/utils/logger_utils.dart';
import '../../data/models/asset_type.dart';
import 'asset_ai_budget.dart';
import 'asset_ai_client.dart';
import 'asset_ai_diagnostics.dart';
import 'asset_ai_prompts.dart';
import 'asset_context_error.dart';
import 'ocr_data_optimizer.dart';

/// 单个批次的请求计划。
class BatchRequest {
  const BatchRequest({
    required this.batchId,
    required this.rowIds,
    required this.tsv,
    required this.assetType,
  });

  /// 唯一批次编号，例如 `B1`、`B2`。
  final String batchId;

  /// 该批次包含的来源行编号（保留原始 row_id）。
  final List<String> rowIds;

  /// 该批次的 TSV 文本（含表头与公共信息注释）。
  final String tsv;

  /// 该批次的资产类型（用于动态选择 System Prompt 输出字段）。
  final AssetType? assetType;
}

/// 单个批次的执行结果。
class BatchResult {
  const BatchResult({
    required this.batchId,
    required this.rowIds,
    required this.content,
    required this.reasoningContent,
    required this.error,
    required this.attempts,
    required this.estimatedInputTokens,
    this.operationId = '',
  });

  final String batchId;
  final List<String> rowIds;

  /// 所属识别操作的唯一编号。
  ///
  /// 用于证明「不同识别请求的结果不会互相污染」：
  /// 调用方可以按 operationId 归属结果，取消后新识别也不会拿到旧结果。
  final String operationId;

  /// AI 返回的原始正文（成功时为 JSON 字符串）。
  final String content;

  final String reasoningContent;

  /// 失败时携带的错误；成功时为 null。
  final AssetAiError? error;

  /// 实际尝试次数（含重试与拆分重试）。
  final int attempts;

  final int estimatedInputTokens;

  /// 是否成功：error 为 null 即视为成功（content 为空时由调用方尝试从
  /// reasoning_content 恢复，避免推理模型被误判为失败）。
  bool get isSuccess => error == null;
}

/// 分批进度回调。
///
/// [completed] 已完成的批次数；[failed] 失败批次数；
/// [total] 总批次数；[currentBatchId] 当前正在处理的批次编号。
typedef BatchProgressCallback =
    void Function({
      required int completed,
      required int failed,
      required int total,
      required String? currentBatchId,
    });

/// 动态分批处理器。
///
/// 职责：
/// 1. 根据预算把候选资产行切分为多个批次（预算包含 System Prompt、表头、
///    JSON 输出预留与协议开销）；
/// 2. 每批保留表头与公共信息，独立 AI 请求；
/// 3. 不携带其他批次聊天历史；
/// 4. 默认并发数为 2，支持串行；
/// 5. 支持取消尚未完成的请求；
/// 6. 支持仅重试失败批次；
/// 7. 上下文超限自动拆分重试，保留已成功批次；
/// 8. 限流按 Retry-After 退避；
/// 9. 单条资产超限时清理无关字段或标记人工复核，不无限拆分。
///
/// 状态隔离（V3.3.1）：
/// - **不保存任何跨请求的实例级结果**，每次 [process] 拥有独立 operationId
///   与独立的请求/重试预算；
/// - 递归拆分直接返回 `List<BatchResult>`，左右子批次结果就地合并；
/// - 取消后不会残留结果，也不影响随后开始的识别请求。
class AssetAiBatchProcessor {
  AssetAiBatchProcessor({
    required AssetAiClient client,
    required AiTokenBudgetService budgetService,
    this.diagnostics,
    this.maxConcurrency = 2,
    this.maxSplitDepth = 3,
    this.rateLimitBaseDelay = const Duration(seconds: 2),
    this.maxTotalRequests = 120,
    this.maxTotalRetries = 20,
  }) : _client = client,
       _budgetService = budgetService;

  final AssetAiClient _client;
  final AiTokenBudgetService _budgetService;

  /// 可选的诊断收集器。
  final AssetAiDiagnostics? diagnostics;

  /// 最大并发批次数（默认 2）。
  final int maxConcurrency;

  /// 上下文超限时单批次最大拆分深度（默认 3）。
  final int maxSplitDepth;

  /// 限流退避基础延迟（默认 2 秒，实际按 Retry-After 调整）。
  final Duration rateLimitBaseDelay;

  /// 单次识别操作允许的最大 AI 请求数（含拆分与重试）。
  ///
  /// 防止拆分递归或持续失败导致无限请求。
  final int maxTotalRequests;

  /// 单次识别操作允许的最大重试次数。
  final int maxTotalRetries;

  static int _operationSeq = 0;

  /// 生成一次识别操作的唯一编号。
  static String nextOperationId() {
    _operationSeq++;
    return 'ocr-${DateTime.now().millisecondsSinceEpoch}-$_operationSeq';
  }

  /// 规划分批。
  ///
  /// [data] 优化后的 OCR 数据；
  /// [uncertainRowIds] 需要送 AI 的来源行编号（来自本地解析结果）；
  /// [systemPrompt] 系统提示词（用于预算计算）。
  List<BatchRequest> planBatches({
    required OptimizedOcrData data,
    required List<String> uncertainRowIds,
    required String systemPrompt,
  }) {
    if (uncertainRowIds.isEmpty) return const <BatchRequest>[];

    final assetType = _resolveAssetType(data.assetType);
    final headerTsv = _buildHeaderTsv(data);
    final systemEstimate = _budgetService.estimate(systemPrompt);
    final headerEstimate = _budgetService.estimate(headerTsv);

    // 单条资产平均 Token 估算：取前几条行的平均长度。
    final uncertainRecords = data.records
        .where((item) => uncertainRowIds.contains(item.rowId))
        .toList(growable: false);
    final perAssetTokens = _estimatePerAssetTokens(uncertainRecords);

    final batchSize = _budgetService.computeBatchSize(
      perAssetTokens: perAssetTokens,
      headerTokens: headerEstimate.tokens,
      // 关键修复：System Prompt 会随每次请求发送，必须计入批次预算，
      // 否则真实请求会超出模型上下文（尤其在输出字段较多的资产类型下）。
      systemPromptTokens: systemEstimate.tokens,
    );

    // 单条就超限：尝试只发 row_id + 行文本（去掉单元格），仍超限则标记人工复核。
    if (batchSize <= 0) {
      return _planOversizedBatches(
        data: data,
        uncertainRecords: uncertainRecords,
        headerTsv: headerTsv,
        assetType: assetType,
        systemPromptTokens: systemEstimate.tokens,
      );
    }

    final batches = <BatchRequest>[];
    var batchIndex = 0;
    for (var i = 0; i < uncertainRecords.length; i += batchSize) {
      batchIndex++;
      final chunk = uncertainRecords.sublist(
        i,
        (i + batchSize > uncertainRecords.length)
            ? uncertainRecords.length
            : i + batchSize,
      );
      final rowIds = chunk.map((item) => item.rowId).toList(growable: false);
      final tsv = _buildBatchTsv(headerTsv: headerTsv, records: chunk);
      batches.add(
        BatchRequest(
          batchId: 'B$batchIndex',
          rowIds: rowIds,
          tsv: tsv,
          assetType: assetType,
        ),
      );
    }
    return batches;
  }

  /// 执行分批分析。
  ///
  /// [batches] 由 [planBatches] 规划；
  /// [onProgress] 进度回调（可选）；
  /// [cancelToken] 取消令牌（可选），取消后未完成的批次会被中断；
  /// [operationId] 本次识别的唯一编号（可选，缺省自动生成）。
  ///
  /// 返回值按「来源批次」展开：一个原始批次被拆分后，其所有子批次结果
  /// 都会出现在返回列表中，不会写入任何实例级暂存字段。
  Future<List<BatchResult>> process({
    required List<BatchRequest> batches,
    BatchProgressCallback? onProgress,
    CancelToken? cancelToken,
    String? operationId,
  }) async {
    if (batches.isEmpty) return const <BatchResult>[];

    final ctx = _RunContext(
      operationId: operationId ?? nextOperationId(),
      cancelToken: cancelToken,
      maxRequests: maxTotalRequests,
      maxRetries: maxTotalRetries,
    );
    final results = <BatchResult>[];
    final total = batches.length;
    var completed = 0;
    var failed = 0;

    // 串行或有限并发执行。
    if (maxConcurrency <= 1) {
      for (final batch in batches) {
        if (_isCancelled(cancelToken)) break;
        onProgress?.call(
          completed: completed,
          failed: failed,
          total: total,
          currentBatchId: batch.batchId,
        );
        final batchResults = await _processWithRecovery(
          batch: batch,
          depth: 0,
          ctx: ctx,
        );
        results.addAll(batchResults);
        if (_allSucceeded(batchResults)) {
          completed++;
        } else if (!_allCancelled(batchResults)) {
          failed++;
        }
      }
    } else {
      // 有限并发：用信号量控制并发数。
      final semaphore = _Semaphore(maxConcurrency);
      final futures = <Future<List<BatchResult>>>[];
      for (final batch in batches) {
        if (_isCancelled(cancelToken)) break;
        futures.add(
          semaphore.run(() async {
            onProgress?.call(
              completed: completed,
              failed: failed,
              total: total,
              currentBatchId: batch.batchId,
            );
            final batchResults = await _processWithRecovery(
              batch: batch,
              depth: 0,
              ctx: ctx,
            );
            if (_allSucceeded(batchResults)) {
              completed++;
            } else if (!_allCancelled(batchResults)) {
              failed++;
            }
            return batchResults;
          }),
        );
      }
      for (final group in await Future.wait(futures)) {
        results.addAll(group);
      }
    }

    onProgress?.call(
      completed: completed,
      failed: failed,
      total: total,
      currentBatchId: null,
    );
    return results;
  }

  /// 仅重试失败的批次。
  ///
  /// 保留已成功批次的结果，只对失败批次重新规划与发送。
  Future<List<BatchResult>> retryFailed({
    required List<BatchResult> previous,
    required OptimizedOcrData data,
    required String systemPrompt,
    BatchProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final failedRowIds = previous
        .where((item) => !item.isSuccess)
        .expand((item) => item.rowIds)
        .toSet()
        .toList();
    if (failedRowIds.isEmpty) return const <BatchResult>[];

    final newBatches = planBatches(
      data: data,
      uncertainRowIds: failedRowIds,
      systemPrompt: systemPrompt,
    );
    final newResults = await process(
      batches: newBatches,
      onProgress: onProgress,
      cancelToken: cancelToken,
      // 重试属于同一次识别操作，延续同一个 operationId。
      operationId: previous.isEmpty ? null : previous.first.operationId,
    );

    // 合并：保留成功的旧结果 + 新结果。
    final merged = <BatchResult>[
      ...previous.where((item) => item.isSuccess),
      ...newResults,
    ];
    return merged;
  }

  /// 带恢复的单批次处理：上下文超限时拆分重试，限流时退避重试。
  ///
  /// 返回列表：未拆分时只有一项；拆分时为左右子批次结果的直接拼接。
  Future<List<BatchResult>> _processWithRecovery({
    required BatchRequest batch,
    required int depth,
    required _RunContext ctx,
  }) async {
    BatchResult terminal(AssetAiError error, {int attempts = 1}) {
      return BatchResult(
        batchId: batch.batchId,
        rowIds: batch.rowIds,
        content: '',
        reasoningContent: '',
        error: error,
        attempts: attempts,
        estimatedInputTokens: 0,
        operationId: ctx.operationId,
      );
    }

    if (depth > maxSplitDepth) {
      return <BatchResult>[
        terminal(
          const AssetAiError(
            kind: AssetAiErrorKind.contextLengthExceeded,
            message:
                '已达到最大拆分深度，仍有批次超过模型上下文容量，'
                '建议减少单次识别的资产数量或人工复核',
          ),
          attempts: depth,
        ),
      ];
    }

    if (_isCancelled(ctx.cancelToken)) {
      return <BatchResult>[
        terminal(
          const AssetAiError(kind: AssetAiErrorKind.cancelled, message: '已取消'),
        ),
      ];
    }

    // 整个识别操作的请求预算，防止拆分 + 重试造成无限请求。
    if (ctx.requests >= ctx.maxRequests) {
      return <BatchResult>[
        terminal(
          const AssetAiError(
            kind: AssetAiErrorKind.contextLengthExceeded,
            message: '本次识别已达到最大请求数，剩余数据未分析，请减少截图范围后重试',
          ),
        ),
      ];
    }
    ctx.requests++;

    final systemPrompt = AssetAiPrompts.buildSystemPrompt(
      assetType: batch.assetType,
    );
    diagnostics?.recordRequest(
      batchId: batch.batchId,
      systemPrompt: systemPrompt,
      userPayload: batch.tsv,
      requestBodyBytes: utf8.encode(batch.tsv).length,
      historyMessageCount: 0,
      toolCount: 0,
    );

    final completion = await _client.complete(
      systemPrompt: systemPrompt,
      userPayload: batch.tsv,
      maxOutputTokens: _budgetService.config.maxOutputTokens,
      jsonMode: true,
      cancelToken: ctx.cancelToken,
    );

    final error = completion.error;
    if (error == null) {
      return <BatchResult>[
        BatchResult(
          batchId: batch.batchId,
          rowIds: batch.rowIds,
          content: completion.content,
          reasoningContent: completion.reasoningContent,
          error: null,
          attempts: depth + 1,
          estimatedInputTokens: completion.estimatedInputTokens,
          operationId: ctx.operationId,
        ),
      ];
    }

    diagnostics?.recordError(
      batchId: batch.batchId,
      error: error,
      httpStatusCode: error.statusCode,
    );

    // 取消错误不重试。
    if (error.kind == AssetAiErrorKind.cancelled) {
      return <BatchResult>[
        BatchResult(
          batchId: batch.batchId,
          rowIds: batch.rowIds,
          content: completion.content,
          reasoningContent: completion.reasoningContent,
          error: error,
          attempts: depth + 1,
          estimatedInputTokens: completion.estimatedInputTokens,
          operationId: ctx.operationId,
        ),
      ];
    }

    // 鉴权、余额、404 等不可恢复错误直接返回。
    if (!error.shouldShrinkBatch && !error.shouldBackoffRetry) {
      return <BatchResult>[
        BatchResult(
          batchId: batch.batchId,
          rowIds: batch.rowIds,
          content: completion.content,
          reasoningContent: completion.reasoningContent,
          error: error,
          attempts: depth + 1,
          estimatedInputTokens: completion.estimatedInputTokens,
          operationId: ctx.operationId,
        ),
      ];
    }

    // 上下文超限 / 请求体超限 / 输出截断：缩小批次重试。
    if (error.shouldShrinkBatch) {
      // 单条资产已无法再拆：返回错误，标记人工复核。
      if (batch.rowIds.length <= 1) {
        return <BatchResult>[
          BatchResult(
            batchId: batch.batchId,
            rowIds: batch.rowIds,
            content: completion.content,
            reasoningContent: completion.reasoningContent,
            error: AssetAiError(
              kind: error.kind,
              message:
                  '来源行 ${batch.rowIds.first} 单条数据仍超过模型预算，'
                  '请人工复核该资产或减少截图中的字段',
              statusCode: error.statusCode,
            ),
            attempts: depth + 1,
            estimatedInputTokens: completion.estimatedInputTokens,
            operationId: ctx.operationId,
          ),
        ];
      }

      // 拆分为两个子批次，递归处理；左右结果直接合并返回。
      final mid = batch.rowIds.length ~/ 2;
      final leftIds = batch.rowIds.sublist(0, mid);
      final rightIds = batch.rowIds.sublist(mid);
      final leftResult = await _processWithRecovery(
        batch: BatchRequest(
          batchId: '${batch.batchId}a',
          rowIds: leftIds,
          tsv: _rebuildTsv(batch, leftIds),
          assetType: batch.assetType,
        ),
        depth: depth + 1,
        ctx: ctx,
      );
      final rightResult = await _processWithRecovery(
        batch: BatchRequest(
          batchId: '${batch.batchId}b',
          rowIds: rightIds,
          tsv: _rebuildTsv(batch, rightIds),
          assetType: batch.assetType,
        ),
        depth: depth + 1,
        ctx: ctx,
      );
      return <BatchResult>[...leftResult, ...rightResult];
    }

    // 限流、超时、网络、5xx：退避重试。
    if (error.shouldBackoffRetry) {
      if (ctx.retries >= ctx.maxRetries) {
        return <BatchResult>[
          BatchResult(
            batchId: batch.batchId,
            rowIds: batch.rowIds,
            content: completion.content,
            reasoningContent: completion.reasoningContent,
            error: error,
            attempts: depth + 1,
            estimatedInputTokens: completion.estimatedInputTokens,
            operationId: ctx.operationId,
          ),
        ];
      }
      ctx.retries++;
      final retryAfter =
          error.retryAfterSeconds ?? rateLimitBaseDelay.inSeconds;
      await Future<void>.delayed(Duration(seconds: retryAfter));
      if (_isCancelled(ctx.cancelToken)) {
        return <BatchResult>[
          terminal(
            const AssetAiError(
              kind: AssetAiErrorKind.cancelled,
              message: '已取消',
            ),
          ),
        ];
      }
      return _processWithRecovery(batch: batch, depth: depth + 1, ctx: ctx);
    }

    return <BatchResult>[
      BatchResult(
        batchId: batch.batchId,
        rowIds: batch.rowIds,
        content: completion.content,
        reasoningContent: completion.reasoningContent,
        error: error,
        attempts: depth + 1,
        estimatedInputTokens: completion.estimatedInputTokens,
        operationId: ctx.operationId,
      ),
    ];
  }

  bool _allSucceeded(List<BatchResult> results) =>
      results.isNotEmpty && results.every((item) => item.isSuccess);

  bool _allCancelled(List<BatchResult> results) =>
      results.isNotEmpty &&
      results.every((item) => item.error?.kind == AssetAiErrorKind.cancelled);

  /// 单条资产超限的特殊批次规划：每条一个批次，仅发送 row_id + 行文本。
  List<BatchRequest> _planOversizedBatches({
    required OptimizedOcrData data,
    required List<AssetRowRecord> uncertainRecords,
    required String headerTsv,
    required AssetType? assetType,
    required int systemPromptTokens,
  }) {
    final batches = <BatchRequest>[];
    var index = 0;
    for (final record in uncertainRecords) {
      index++;
      // 单条超限时进一步清理：只保留 row_id + 行文本（去掉单元格拆分）。
      final minimalTsv = '$headerTsv\n${record.rowId}\t${record.text}';
      batches.add(
        BatchRequest(
          batchId: 'B$index',
          rowIds: <String>[record.rowId],
          tsv: minimalTsv,
          assetType: assetType,
        ),
      );
    }
    LoggerUtils.w(
      '单条资产数据已超过预算，已规划 ${batches.length} 个最小批次（仅 row_id + 行文本），'
      '建议人工复核',
    );
    return batches;
  }

  String _buildHeaderTsv(OptimizedOcrData data) {
    final buffer = StringBuffer();
    if (data.provider != null) {
      buffer.writeln('# Provider: ${data.provider}');
    }
    if (data.region != null) {
      buffer.writeln('# Region: ${data.region}');
    }
    if (data.assetType != null) {
      buffer.writeln('# AssetType: ${data.assetType}');
    }
    buffer.writeln('row_id\t${data.header.join('\t')}');
    return buffer.toString().trimRight();
  }

  String _buildBatchTsv({
    required String headerTsv,
    required List<AssetRowRecord> records,
  }) {
    // 表头与第一条数据行之间必须有换行：
    // 早期实现直接 `StringBuffer(headerTsv)` 后 writeln，会把第一条数据
    // 追加到表头行末尾（row_id 丢失、首行资产被模型误读）。
    final buffer = StringBuffer('$headerTsv\n');
    for (final record in records) {
      if (record.isHeader || record.filtered) continue;
      if (record.cells.isEmpty) {
        buffer.writeln('${record.rowId}\t${_escape(record.text)}');
        continue;
      }
      buffer.writeln(
        '${record.rowId}\t${record.cells.map(_escape).join('\t')}',
      );
    }
    return buffer.toString().trimRight();
  }

  String _rebuildTsv(BatchRequest original, List<String> rowIds) {
    // 从原 TSV 中提取指定 row_id 的行，保留表头与公共信息。
    final lines = original.tsv.split('\n');
    final headerLines = <String>[];
    final dataLines = <String>[];
    for (final line in lines) {
      if (line.startsWith('#') || line.startsWith('row_id')) {
        headerLines.add(line);
      } else {
        dataLines.add(line);
      }
    }
    final selected = dataLines.where((line) {
      final parts = line.split('\t');
      final rowId = parts.isNotEmpty ? parts.first : null;
      return rowId != null && rowIds.contains(rowId);
    }).toList();
    return <String>[...headerLines, ...selected].join('\n');
  }

  int _estimatePerAssetTokens(List<AssetRowRecord> records) {
    if (records.isEmpty) return 100;
    final sample = records.take(5).toList();
    var total = 0;
    for (final record in sample) {
      final text = record.cells.isEmpty ? record.text : record.cells.join('\t');
      total += _budgetService.estimate('${record.rowId}\t$text').tokens;
    }
    return (total / sample.length).ceil();
  }

  AssetType? _resolveAssetType(String? wire) {
    if (wire == null) return null;
    return AssetType.fromWire(wire);
  }

  String _escape(String value) {
    if (value.isEmpty) return '';
    return value
        .replaceAll('\t', ' ')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .trim();
  }

  bool _isCancelled(CancelToken? token) {
    if (token == null) return false;
    return token.isCancelled;
  }
}

/// 单次识别操作的运行上下文。
///
/// 所有可变状态（请求数、重试数、operationId）都随一次 [process] 创建，
/// 不挂在处理器实例上，因此两次并发识别互不影响。
class _RunContext {
  _RunContext({
    required this.operationId,
    required this.cancelToken,
    required this.maxRequests,
    required this.maxRetries,
  });

  final String operationId;
  final CancelToken? cancelToken;
  final int maxRequests;
  final int maxRetries;

  int requests = 0;
  int retries = 0;
}

/// 简单的并发信号量。
class _Semaphore {
  _Semaphore(this.maxConcurrency);

  final int maxConcurrency;
  int _running = 0;

  Future<T> run<T>(Future<T> Function() task) async {
    while (_running >= maxConcurrency) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    _running++;
    try {
      return await task();
    } finally {
      _running--;
    }
  }
}
