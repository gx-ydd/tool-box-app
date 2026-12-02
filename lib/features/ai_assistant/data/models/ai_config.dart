import 'dart:convert';

import 'ai_budget_config.dart';

/// AI 服务配置。
///
/// 注意：`API Key` 不在此模型中，统一由 `SecureStorageService` 保存。
///
/// V2 资产识别预算配置（[budget]）为可选字段，旧配置未持久化时回退默认值，
/// 保证向后兼容。
class AiConfig {
  const AiConfig({
    this.name = 'OpenAI',
    this.baseUrl = 'https://api.openai.com/v1',
    this.model = 'gpt-4o-mini',
    this.temperature = 0.7,
    this.maxTokens = 1024,
    this.timeoutSeconds = 60,
    this.streamEnabled = true,
    this.toolsEnabled = true,
    this.budget = const AiBudgetConfig(),
  });

  /// 服务名称，仅用于界面展示。
  final String name;

  /// OpenAI 兼容接口的 Base URL，可带或不带 `/v1`。
  final String baseUrl;
  final String model;
  final double temperature;
  final int maxTokens;
  final int timeoutSeconds;
  final bool streamEnabled;

  /// 是否启用 Tool Calling。关闭后使用本地任务上下文注入的降级方案。
  final bool toolsEnabled;

  /// 资产识别的 Token 预算与分批配置（可选）。
  ///
  /// 仅影响资产 AI 分析，不影响普通聊天。null 时使用默认值。
  final AiBudgetConfig? budget;

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  /// 获取生效的预算配置（null 时回退默认）。
  AiBudgetConfig get effectiveBudget => budget ?? const AiBudgetConfig();

  AiConfig copyWith({
    String? name,
    String? baseUrl,
    String? model,
    double? temperature,
    int? maxTokens,
    int? timeoutSeconds,
    bool? streamEnabled,
    bool? toolsEnabled,
    AiBudgetConfig? Function()? budget,
  }) {
    return AiConfig(
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      temperature: temperature ?? this.temperature,
      maxTokens: maxTokens ?? this.maxTokens,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      streamEnabled: streamEnabled ?? this.streamEnabled,
      toolsEnabled: toolsEnabled ?? this.toolsEnabled,
      budget: budget != null ? budget() : this.budget,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'baseUrl': baseUrl,
    'model': model,
    'temperature': temperature,
    'maxTokens': maxTokens,
    'timeoutSeconds': timeoutSeconds,
    'streamEnabled': streamEnabled,
    'toolsEnabled': toolsEnabled,
    if (budget != null) 'budget': budget!.toJson(),
  };

  String encode() => jsonEncode(toJson());

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    final rawBudget = json['budget'];
    return AiConfig(
      name: (json['name'] as String?) ?? 'OpenAI',
      baseUrl: (json['baseUrl'] as String?) ?? 'https://api.openai.com/v1',
      model: (json['model'] as String?) ?? 'gpt-4o-mini',
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
      maxTokens: (json['maxTokens'] as num?)?.toInt() ?? 1024,
      timeoutSeconds: (json['timeoutSeconds'] as num?)?.toInt() ?? 60,
      streamEnabled: (json['streamEnabled'] as bool?) ?? true,
      toolsEnabled: (json['toolsEnabled'] as bool?) ?? true,
      budget: rawBudget is Map<String, dynamic>
          ? AiBudgetConfig.fromJson(rawBudget)
          : null,
    );
  }

  static AiConfig decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic>) return AiConfig.fromJson(json);
    } on FormatException {
      // 配置损坏时回退到默认值，避免启动失败。
    }
    return const AiConfig();
  }
}
