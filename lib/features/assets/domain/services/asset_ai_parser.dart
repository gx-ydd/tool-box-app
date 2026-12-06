import 'dart:convert';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/models/ocr_result.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../../../core/utils/ocr_layout_parser.dart';
import '../../data/models/asset_draft.dart';
import '../../data/models/asset_type.dart';
import 'asset_ai_budget.dart';
import 'asset_ai_batch_processor.dart';
import 'asset_ai_client.dart';
import 'asset_ai_diagnostics.dart';
import 'asset_ai_prompts.dart';
import 'asset_context_error.dart';
import 'asset_evidence_validator.dart';
import 'asset_field_extractor.dart';
import 'asset_local_parser.dart';
import 'asset_result_merger.dart';
import 'ocr_data_optimizer.dart';

/// AI 返回内容不是合法 JSON 时抛出，携带原始文本供界面排查。
class AssetAiFormatException extends AppException {
  const AssetAiFormatException(String message, {required this.rawResponse})
    : super(AppErrorType.server, message);

  /// 模型原始返回（可能为空字符串）。
  final String rawResponse;
}

/// 资产 AI 分析各阶段统计指标，用于页面展示与诊断。
class AnalysisStatistics {
  const AnalysisStatistics({
    required this.rawOcrChars,
    required this.optimizedChars,
    required this.estimatedTokens,
    required this.compressionRatio,
    required this.totalCandidates,
    required this.localParsedCount,
    required this.aiAnalyzedCount,
    required this.batchCount,
    required this.completedBatches,
    required this.failedBatches,
  });

  /// OCR 原始字符数。
  final int rawOcrChars;

  /// 优化后（TSV）字符数。
  final int optimizedChars;

  /// 估算 Token 数量（保守估算，标记为估算值）。
  final int estimatedTokens;

  /// 压缩比例（optimizedChars / rawOcrChars）。
  final double compressionRatio;

  /// 候选资产总行数。
  final int totalCandidates;

  /// 本地直接解析的资产数量。
  final int localParsedCount;

  /// 需要送 AI 分析的资产数量。
  final int aiAnalyzedCount;

  /// AI 总批次数量。
  final int batchCount;

  /// 成功批次数。
  final int completedBatches;

  /// 失败批次数。
  final int failedBatches;
}

/// AI 结构化分析结果。
class AssetParseResult {
  const AssetParseResult({
    required this.drafts,
    this.warnings = const <String>[],
    this.truncated = false,
    this.statistics,
  });

  final List<AssetDraft> drafts;

  /// 全局警告（与单个资产无关），例如「批次 B2 失败，已标记缺失」。
  final List<String> warnings;

  /// OCR 文本是否因超长被截断（新方案改为分批，正常情况下恒为 false；
  /// 保留字段以兼容旧测试与调用方）。
  final bool truncated;

  /// 各阶段统计指标（页面展示用）。
  final AnalysisStatistics? statistics;
}

/// 资产结构化解析协调器。
///
/// V2 架构（OCR 数据过大专项优化）：
/// 1. [OcrDataOptimizer] 把完整 OCR 数据清洗为紧凑 TSV，去除 BoundingBox、
///    坐标、重复 raw_text、tokens，输出表头 + 公共信息 + 资产行；
/// 2. [AssetLocalParser] 用本地规则高置信度提取实例 ID/IP/到期时间等字段，
///    直接生成草稿；不确定的行连同表头上下文送 AI；
/// 3. [AiTokenBudgetService] 计算预算，[AssetAiBatchProcessor] 按预算动态分批，
///    每批独立 AI 请求，不携带其他批次聊天历史；
/// 4. [AssetResultMerger] 在本地合并所有批次结果，做字段来源校验、重复检测、
///    缺失检查、虚构检查，禁止把全部批次再发给 AI 汇总；
/// 5. 资产分析与普通 AI 聊天会话彻底解耦：仅复用 API Key/BaseURL/Model/Dio，
///    不复用聊天历史、运维 System Prompt、任务工具。
///
/// 可靠性策略保留：
/// - 请求使用 `response_format = json_object`（不支持时客户端自动降级）；
/// - 输出被 `finish_reason=length` 截断时由 BatchProcessor 自动缩小批次重试；
/// - 解析失败时做一次「格式修复」调用，仍失败才报错；
/// - 模型输出必须通过本地证据校验，未经用户确认不会写库。
class AssetAiParser {
  AssetAiParser({
    required AssetAiClient aiClient,
    AssetEvidenceValidator evidenceValidator = const AssetEvidenceValidator(),
    AssetFieldExtractor fieldExtractor = const AssetFieldExtractor(),
    OcrDataOptimizer optimizer = const OcrDataOptimizer(),
    AssetLocalParser? localParser,
    AiTokenBudgetService budgetService = const AiTokenBudgetService(),
    AssetAiBatchProcessor? batchProcessor,
    AssetResultMerger merger = const AssetResultMerger(),
    AssetAiDiagnostics? diagnostics,
  }) : _aiClient = aiClient,
       _evidenceValidator = evidenceValidator,
       _fieldExtractor = fieldExtractor,
       _optimizer = optimizer,
       _localParser = localParser ?? AssetLocalParser(),
       _budgetService = budgetService,
       _batchProcessor =
           batchProcessor ??
           AssetAiBatchProcessor(
             client: aiClient,
             budgetService: budgetService,
             diagnostics: diagnostics,
           ),
       _merger = merger,
       _diagnostics = diagnostics;

  final AssetAiClient _aiClient;
  final AssetEvidenceValidator _evidenceValidator;
  final AssetFieldExtractor _fieldExtractor;
  final OcrDataOptimizer _optimizer;
  final AssetLocalParser _localParser;
  final AiTokenBudgetService _budgetService;
  final AssetAiBatchProcessor _batchProcessor;
  final AssetResultMerger _merger;
  final AssetAiDiagnostics? _diagnostics;

  /// 修复调用时回传的最大字符数。
  static const int maxRepairInput = 24000;

  Future<AssetParseResult> parse({
    required OcrResult ocrResult,
    required List<OcrRow> rows,
  }) async {
    final rawText = ocrResult.rawText.trim();
    if (rawText.isEmpty) {
      throw const AppException(AppErrorType.validation, '识别文本为空，无法进行 AI 分析');
    }

    // 阶段 1：OCR 数据优化为紧凑 TSV。
    final optimized = _optimizer.optimize(
      ocrResult: ocrResult,
      rows: rows,
      hints: _fieldExtractor.extract(ocrResult, rows: rows),
    );
    final optimizedEstimate = _budgetService.estimate(optimized.tsv);
    _diagnostics?.recordOptimization(optimized, optimizedEstimate);

    // 阶段 2：本地规则解析。
    final localOutcome = _localParser.parse(optimized);

    // 阶段 3：预算校验与分批规划。
    _budgetService.validate();
    final assetType = _resolveAssetType(optimized.assetType);
    final systemPrompt = AssetAiPrompts.buildSystemPrompt(assetType: assetType);

    final batches = _batchProcessor.planBatches(
      data: optimized,
      uncertainRowIds: localOutcome.uncertainRowIds,
      systemPrompt: systemPrompt,
    );

    _diagnostics?.recordBatchPlan(
      batchCount: batches.length,
      assetCount: optimized.assetRowCount,
      localParsedCount: localOutcome.assets.length,
      aiAnalyzedCount: localOutcome.needsAiCount,
    );

    // 阶段 4：执行分批 AI 分析（或全部本地解析完成时跳过 AI）。
    final batchWarnings = <String>[];
    final List<BatchResult> batchResults;
    if (batches.isEmpty) {
      batchResults = const <BatchResult>[];
    } else {
      // 每次识别拥有独立 operationId 与预算；拆分产生的子批次结果
      // 已在 process 内部合并返回，不再需要跨请求读取实例级暂存结果。
      final allResults = await _batchProcessor.process(
        batches: batches,
        operationId: AssetAiBatchProcessor.nextOperationId(),
      );

      // 标记失败批次。
      for (final failure in allResults.where((item) => !item.isSuccess)) {
        final error = failure.error;
        if (error == null) continue;
        if (error.kind == AssetAiErrorKind.cancelled) continue;
        batchWarnings.add(
          '批次 ${failure.batchId} 分析失败：${error.message}'
          '（涉及来源行 ${failure.rowIds.join(', ')}）',
        );
      }
      batchResults = allResults;
    }

    // 阶段 5：解析每个成功批次的 JSON 内容为草稿。
    final aiDrafts = <AssetDraft>[];
    for (final result in batchResults) {
      if (!result.isSuccess) continue;
      final drafts = await _parseBatchContent(
        result.content,
        reasoning: result.reasoningContent,
        ocrText: rawText,
        assetType: assetType,
      );
      aiDrafts.addAll(drafts);
    }

    // 阶段 6：本地结果合并。
    final expectedRowIds = optimized.records
        .where((item) => !item.isHeader && !item.filtered)
        .map((item) => item.rowId)
        .toList(growable: false);

    final hints = _fieldExtractor.extractFromText(rawText);
    final report = _merger.merge(
      localOutcome: localOutcome,
      aiItems: aiDrafts,
      expectedRowIds: expectedRowIds,
      ocrText: rawText,
      hints: hints,
    );

    final completedBatches = batchResults
        .where((item) => item.isSuccess)
        .length;
    final failedBatches = batchResults.where((item) => !item.isSuccess).length;

    return AssetParseResult(
      drafts: report.drafts,
      warnings: <String>[...batchWarnings, ...report.warnings],
      truncated: false,
      statistics: AnalysisStatistics(
        rawOcrChars: optimized.rawChars,
        optimizedChars: optimized.optimizedChars,
        estimatedTokens: optimizedEstimate.tokens,
        compressionRatio: optimized.compressionRatio,
        totalCandidates: optimized.assetRowCount,
        localParsedCount: localOutcome.assets.length,
        aiAnalyzedCount: localOutcome.needsAiCount,
        batchCount: batches.length,
        completedBatches: completedBatches,
        failedBatches: failedBatches,
      ),
    );
  }

  /// 解析单个批次的 AI 返回内容为草稿列表。
  ///
  /// 保留原有的 JSON 宽松解析、Markdown 代码块剥离、行尾逗号容忍、
  /// 推理内容恢复与一次格式修复调用。
  Future<List<AssetDraft>> _parseBatchContent(
    String content, {
    required String reasoning,
    required String ocrText,
    required AssetType? assetType,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      // 推理模型兜底：从 reasoning_content 中尝试恢复 JSON。
      final recovered = _tryParseReasoning(reasoning, ocrText: ocrText);
      if (recovered != null) return recovered;

      // 再请求一次，明确要求直接输出 JSON（不分批，单次重试）。
      final retry = await _retryWithoutReasoning(
        ocrText: ocrText,
        assetType: assetType,
      );
      final retryContent = retry.content.trim();
      if (retryContent.isEmpty) {
        LoggerUtils.w('AI 批次正文与重试均为空');
        return const <AssetDraft>[];
      }
      try {
        return _parseContent(retryContent, ocrText: ocrText);
      } on AssetAiFormatException {
        return const <AssetDraft>[];
      }
    }

    try {
      return _parseContent(trimmed, ocrText: ocrText);
    } on AssetAiFormatException catch (first) {
      LoggerUtils.w('AI 返回非 JSON，尝试一次格式修复（长度 ${trimmed.length}）');
      final repaired = await _repair(first.rawResponse);
      final repairedContent = repaired.content.trim();
      if (repairedContent.isEmpty) return const <AssetDraft>[];
      try {
        return _parseContent(repairedContent, ocrText: ocrText);
      } on AssetAiFormatException {
        LoggerUtils.w('格式修复后仍非 JSON，跳过该批次');
        return const <AssetDraft>[];
      }
    }
  }

  /// 正文为空时再请求一次，明确禁止输出思考过程。
  Future<AssetAiCompletion> _retryWithoutReasoning({
    required String ocrText,
    required AssetType? assetType,
  }) {
    final prompt =
        '${AssetAiPrompts.buildSystemPrompt(assetType: assetType)}\n\n'
        '重要：上一次只返回了推理内容。本次请直接输出最终 JSON，'
        '不要输出任何思考过程、分析步骤或解释文字。';
    return _aiClient.complete(
      systemPrompt: prompt,
      userPayload: ocrText.length > AppConstants.maxOcrTextForAi
          ? ocrText.substring(0, AppConstants.maxOcrTextForAi)
          : ocrText,
      maxOutputTokens: _budgetService.config.maxOutputTokens,
      jsonMode: true,
    );
  }

  /// 推理模型的兜底：少数兼容服务把完整答案放在 `reasoning_content` 里。
  List<AssetDraft>? _tryParseReasoning(
    String reasoning, {
    required String ocrText,
  }) {
    if (reasoning.isEmpty) return null;
    final decoded = _decodeJson(reasoning);
    final hasAssets =
        (decoded is Map<String, dynamic> && decoded['assets'] is List) ||
        decoded is List;
    if (!hasAssets) return null;
    try {
      return _parseContent(reasoning, ocrText: ocrText);
    } on AppException {
      return null;
    }
  }

  /// 让模型把上一次的自由文本改写成约定结构。
  Future<AssetAiCompletion> _repair(String raw) {
    final input = raw.length > maxRepairInput
        ? raw.substring(0, maxRepairInput)
        : raw;
    return _aiClient.complete(
      systemPrompt: AssetAiPrompts.repairPrompt,
      userPayload: input,
      maxOutputTokens: _budgetService.config.maxOutputTokens,
      jsonMode: true,
    );
  }

  List<AssetDraft> _parseContent(String response, {required String ocrText}) {
    final decoded = _decodeJson(response);
    if (decoded == null) {
      throw AssetAiFormatException(
        'AI 返回的内容不是 JSON，无法解析资产。',
        rawResponse: response,
      );
    }

    final List<dynamic> assets;
    String? providerFallback;
    if (decoded is List) {
      assets = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final raw = decoded['assets'];
      if (raw is! List) {
        throw AssetAiFormatException(
          'AI 返回的 JSON 缺少 assets 数组。',
          rawResponse: response,
        );
      }
      assets = raw;
      final provider = decoded['provider'];
      if (provider is String) providerFallback = provider;
    } else {
      throw AssetAiFormatException('AI 返回的 JSON 结构不正确。', rawResponse: response);
    }

    final drafts = <AssetDraft>[];
    for (final item in assets) {
      if (item is! Map) {
        throw AssetAiFormatException('AI 返回的资产条目格式不正确。', rawResponse: response);
      }
      final map = item.map((key, value) => MapEntry(key.toString(), value));
      if (providerFallback != null && map['provider'] == null) {
        map['provider'] = providerFallback;
      }
      final draft = AssetDraft.fromAiJson(map);
      drafts.add(_evidenceValidator.verify(draft, ocrText: ocrText));
    }
    return drafts;
  }

  /// 宽松解析：允许模型包裹代码块、前后说明文字或行尾多余逗号。
  Object? _decodeJson(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final candidates = <String>{text};
    final fenced = _stripCodeFence(text);
    if (fenced != null) candidates.add(fenced);

    for (final candidate in candidates) {
      final direct = _tryDecode(candidate);
      if (direct != null) return direct;
      final sliced = _sliceJson(candidate);
      if (sliced != null) {
        final parsed = _tryDecode(sliced);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  String? _stripCodeFence(String text) {
    final fenceIndex = text.indexOf('```');
    if (fenceIndex < 0) return null;
    final start = text.indexOf('\n', fenceIndex);
    final end = text.lastIndexOf('```');
    if (start < 0 || end <= start) return null;
    return text.substring(start + 1, end).trim();
  }

  String? _sliceJson(String text) {
    final objectStart = text.indexOf('{');
    final arrayStart = text.indexOf('[');
    final int start;
    if (objectStart < 0) {
      start = arrayStart;
    } else if (arrayStart < 0) {
      start = objectStart;
    } else {
      start = objectStart < arrayStart ? objectStart : arrayStart;
    }
    final objectEnd = text.lastIndexOf('}');
    final arrayEnd = text.lastIndexOf(']');
    final end = objectEnd > arrayEnd ? objectEnd : arrayEnd;
    if (start < 0 || end <= start) return null;
    return text.substring(start, end + 1);
  }

  Object? _tryDecode(String candidate) {
    for (final attempt in <String>[
      candidate,
      _removeTrailingCommas(candidate),
    ]) {
      try {
        return jsonDecode(attempt);
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  String _removeTrailingCommas(String value) {
    return value.replaceAllMapped(
      RegExp(r',\s*([}\]])'),
      (match) => match.group(1)!,
    );
  }

  AssetType? _resolveAssetType(String? wire) {
    if (wire == null) return null;
    return AssetType.fromWire(wire);
  }
}
