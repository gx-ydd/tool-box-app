/// 资产识别的 Token 预算与分批配置。
///
/// 属于 AI 服务配置的一部分，与 [AiConfig] 同层；
/// assets 模块依赖 ai_assistant 是允许的（assets 已依赖 ai_text_client）。
class AiBudgetConfig {
  const AiBudgetConfig({
    this.modelContextWindow = 32000,
    this.maxInputTokens = 24000,
    this.maxOutputTokens = 4096,
    this.tokenSafetyMargin = 1024,
    this.assetBatchMaxSize = 20,
    this.assetBatchConcurrency = 2,
    this.assetBatchMaxRetry = 2,
    this.maxSplitDepth = 3,
  });

  /// 模型上下文容量（Token）。未知模型时使用保守默认值 32000。
  final int modelContextWindow;

  /// 单次请求最大输入 Token（含 System Prompt + OCR 数据 + 协议开销）。
  final int maxInputTokens;

  /// 单次请求预留的最大输出 Token。
  final int maxOutputTokens;

  /// Token 安全余量，预留分词误差与协议开销。
  final int tokenSafetyMargin;

  /// 单批最大资产数量。
  final int assetBatchMaxSize;

  /// 最大并发批次数。
  final int assetBatchConcurrency;

  /// 单批次最大重试次数。
  final int assetBatchMaxRetry;

  /// 上下文超限时单批次最大拆分深度，避免无限拆分。
  final int maxSplitDepth;

  /// 可用输入预算 = 模型容量 - 输出预留 - 安全余量。
  int get availableInputBudget =>
      (modelContextWindow - maxOutputTokens - tokenSafetyMargin).clamp(
        2048,
        modelContextWindow,
      );

  /// 单批实际可用输入预算 = 单次最大输入 - 协议开销预留。
  ///
  /// 协议开销按经验值 256 Token 预留（覆盖 messages 包装、role 字段等）。
  int get perBatchInputBudget =>
      (maxInputTokens - 256).clamp(1024, maxInputTokens);

  AiBudgetConfig copyWith({
    int? modelContextWindow,
    int? maxInputTokens,
    int? maxOutputTokens,
    int? tokenSafetyMargin,
    int? assetBatchMaxSize,
    int? assetBatchConcurrency,
    int? assetBatchMaxRetry,
    int? maxSplitDepth,
  }) {
    return AiBudgetConfig(
      modelContextWindow: modelContextWindow ?? this.modelContextWindow,
      maxInputTokens: maxInputTokens ?? this.maxInputTokens,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
      tokenSafetyMargin: tokenSafetyMargin ?? this.tokenSafetyMargin,
      assetBatchMaxSize: assetBatchMaxSize ?? this.assetBatchMaxSize,
      assetBatchConcurrency:
          assetBatchConcurrency ?? this.assetBatchConcurrency,
      assetBatchMaxRetry: assetBatchMaxRetry ?? this.assetBatchMaxRetry,
      maxSplitDepth: maxSplitDepth ?? this.maxSplitDepth,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'modelContextWindow': modelContextWindow,
    'maxInputTokens': maxInputTokens,
    'maxOutputTokens': maxOutputTokens,
    'tokenSafetyMargin': tokenSafetyMargin,
    'assetBatchMaxSize': assetBatchMaxSize,
    'assetBatchConcurrency': assetBatchConcurrency,
    'assetBatchMaxRetry': assetBatchMaxRetry,
    'maxSplitDepth': maxSplitDepth,
  };

  factory AiBudgetConfig.fromJson(Map<String, dynamic> json) {
    int? asInt(Object? value) => value is num
        ? value.toInt()
        : (value is String ? int.tryParse(value) : null);
    return AiBudgetConfig(
      modelContextWindow: asInt(json['modelContextWindow']) ?? 32000,
      maxInputTokens: asInt(json['maxInputTokens']) ?? 24000,
      maxOutputTokens: asInt(json['maxOutputTokens']) ?? 4096,
      tokenSafetyMargin: asInt(json['tokenSafetyMargin']) ?? 1024,
      assetBatchMaxSize: asInt(json['assetBatchMaxSize']) ?? 20,
      assetBatchConcurrency: asInt(json['assetBatchConcurrency']) ?? 2,
      assetBatchMaxRetry: asInt(json['assetBatchMaxRetry']) ?? 2,
      maxSplitDepth: asInt(json['maxSplitDepth']) ?? 3,
    );
  }
}
