import '../../../../core/utils/logger_utils.dart';
import 'asset_ai_budget.dart';
import 'asset_context_error.dart';
import 'ocr_data_optimizer.dart';

/// 资产 AI 分析各阶段诊断快照。
///
/// 在 Debug 环境记录各处理阶段的关键指标，**不**记录完整 OCR 原文与 API Key。
/// 用于定位「数据过大」的真实原因，并验证优化效果。
class AnalysisDiagnostics {
  AnalysisDiagnostics({
    required this.stage,
    required this.timestamp,
    this.rawOcrChars,
    this.optimizedChars,
    this.estimatedTokens,
    this.bytes,
    this.systemPromptChars,
    this.systemPromptTokens,
    this.batchCount,
    this.assetCount,
    this.localParsedCount,
    this.aiAnalyzedCount,
    this.historyMessageCount,
    this.toolCount,
    this.requestBodyBytes,
    this.httpStatusCode,
    this.errorKind,
    this.errorMessage,
    this.modelUsage,
  });

  final String stage;
  final DateTime timestamp;

  final int? rawOcrChars;
  final int? optimizedChars;
  final int? estimatedTokens;
  final int? bytes;

  final int? systemPromptChars;
  final int? systemPromptTokens;

  final int? batchCount;
  final int? assetCount;
  final int? localParsedCount;
  final int? aiAnalyzedCount;

  /// 历史消息数量（资产分析应为 0，验证解耦）。
  final int? historyMessageCount;

  /// Tool Calling 工具数量（资产分析应为 0，验证解耦）。
  final int? toolCount;

  final int? requestBodyBytes;
  final int? httpStatusCode;

  final AssetAiErrorKind? errorKind;
  final String? errorMessage;

  /// 模型返回的 usage 数据（如果服务支持）。
  final ModelUsage? modelUsage;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'stage': stage,
      'timestamp': timestamp.toIso8601String(),
      if (rawOcrChars != null) 'raw_ocr_chars': rawOcrChars,
      if (optimizedChars != null) 'optimized_chars': optimizedChars,
      if (estimatedTokens != null) 'estimated_tokens': estimatedTokens,
      if (bytes != null) 'bytes': bytes,
      if (systemPromptChars != null) 'system_prompt_chars': systemPromptChars,
      if (systemPromptTokens != null)
        'system_prompt_tokens': systemPromptTokens,
      if (batchCount != null) 'batch_count': batchCount,
      if (assetCount != null) 'asset_count': assetCount,
      if (localParsedCount != null) 'local_parsed_count': localParsedCount,
      if (aiAnalyzedCount != null) 'ai_analyzed_count': aiAnalyzedCount,
      if (historyMessageCount != null)
        'history_message_count': historyMessageCount,
      if (toolCount != null) 'tool_count': toolCount,
      if (requestBodyBytes != null) 'request_body_bytes': requestBodyBytes,
      if (httpStatusCode != null) 'http_status_code': httpStatusCode,
      if (errorKind != null) 'error_kind': errorKind!.name,
      if (errorMessage != null) 'error_message': errorMessage,
      if (modelUsage != null) 'model_usage': modelUsage!.toJson(),
    };
  }
}

/// 模型 usage 数据（OpenAI 兼容服务返回）。
class ModelUsage {
  const ModelUsage({
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
  });

  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (promptTokens != null) 'prompt_tokens': promptTokens,
    if (completionTokens != null) 'completion_tokens': completionTokens,
    if (totalTokens != null) 'total_tokens': totalTokens,
  };
}

/// 诊断收集器：在 Debug 环境输出各阶段指标。
///
/// 约定：
/// - 不输出完整 OCR 原文（可能含敏感业务信息）；
/// - 不输出 API Key（[LoggerUtils.maskSecret] 已统一脱敏）；
/// - 输出字符数/字节数/Token 估算/批次/HTTP 状态/错误类型。
class AssetAiDiagnostics {
  AssetAiDiagnostics({bool enabled = true}) : _enabled = enabled;

  final bool _enabled;
  final List<AnalysisDiagnostics> _records = <AnalysisDiagnostics>[];

  List<AnalysisDiagnostics> get records =>
      List<AnalysisDiagnostics>.unmodifiable(_records);

  void record(AnalysisDiagnostics snapshot) {
    if (!_enabled) return;
    _records.add(snapshot);
    LoggerUtils.d(_format(snapshot));
  }

  /// 记录 OCR 优化阶段。
  void recordOptimization(OptimizedOcrData data, TokenEstimate estimate) {
    record(
      AnalysisDiagnostics(
        stage: 'ocr_optimize',
        timestamp: DateTime.now(),
        rawOcrChars: data.rawChars,
        optimizedChars: data.optimizedChars,
        estimatedTokens: estimate.tokens,
        bytes: estimate.bytes,
        assetCount: data.assetRowCount,
      ),
    );
  }

  /// 记录分批计划。
  void recordBatchPlan({
    required int batchCount,
    required int assetCount,
    required int localParsedCount,
    required int aiAnalyzedCount,
  }) {
    record(
      AnalysisDiagnostics(
        stage: 'batch_plan',
        timestamp: DateTime.now(),
        batchCount: batchCount,
        assetCount: assetCount,
        localParsedCount: localParsedCount,
        aiAnalyzedCount: aiAnalyzedCount,
      ),
    );
  }

  /// 记录单次 AI 请求。
  void recordRequest({
    required String batchId,
    required String systemPrompt,
    required String userPayload,
    required int requestBodyBytes,
    required int historyMessageCount,
    required int toolCount,
  }) {
    record(
      AnalysisDiagnostics(
        stage: 'ai_request_$batchId',
        timestamp: DateTime.now(),
        systemPromptChars: systemPrompt.length,
        systemPromptTokens: AiTokenBudgetService.utf8Length(systemPrompt) ~/ 4,
        optimizedChars: userPayload.length,
        bytes: AiTokenBudgetService.utf8Length(userPayload),
        requestBodyBytes: requestBodyBytes,
        historyMessageCount: historyMessageCount,
        toolCount: toolCount,
      ),
    );
  }

  /// 记录 AI 错误。
  void recordError({
    required String batchId,
    required AssetAiError error,
    int? httpStatusCode,
  }) {
    record(
      AnalysisDiagnostics(
        stage: 'ai_error_$batchId',
        timestamp: DateTime.now(),
        errorKind: error.kind,
        errorMessage: error.message,
        httpStatusCode: httpStatusCode ?? error.statusCode,
      ),
    );
  }

  String _format(AnalysisDiagnostics snapshot) {
    final parts = <String>['[AssetAI/${snapshot.stage}]'];
    void add(String key, Object? value) {
      if (value != null) parts.add('$key=$value');
    }

    add('raw_chars', snapshot.rawOcrChars);
    add('opt_chars', snapshot.optimizedChars);
    add('tokens', snapshot.estimatedTokens);
    add('bytes', snapshot.bytes);
    add('sys_chars', snapshot.systemPromptChars);
    add('sys_tokens', snapshot.systemPromptTokens);
    add('batches', snapshot.batchCount);
    add('assets', snapshot.assetCount);
    add('local', snapshot.localParsedCount);
    add('ai', snapshot.aiAnalyzedCount);
    add('history', snapshot.historyMessageCount);
    add('tools', snapshot.toolCount);
    add('req_bytes', snapshot.requestBodyBytes);
    add('http', snapshot.httpStatusCode);
    add('err_kind', snapshot.errorKind?.name);
    if (snapshot.errorMessage != null) {
      parts.add('err=${LoggerUtils.redact(snapshot.errorMessage!)}');
    }
    return parts.join(' ');
  }

  void clear() => _records.clear();
}
