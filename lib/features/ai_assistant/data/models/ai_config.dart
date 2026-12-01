import 'dart:convert';

/// AI 服务配置。
///
/// 注意：`API Key` 不在此模型中，统一由 `SecureStorageService` 保存。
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

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  AiConfig copyWith({
    String? name,
    String? baseUrl,
    String? model,
    double? temperature,
    int? maxTokens,
    int? timeoutSeconds,
    bool? streamEnabled,
    bool? toolsEnabled,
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
  };

  String encode() => jsonEncode(toJson());

  factory AiConfig.fromJson(Map<String, dynamic> json) {
    return AiConfig(
      name: (json['name'] as String?) ?? 'OpenAI',
      baseUrl: (json['baseUrl'] as String?) ?? 'https://api.openai.com/v1',
      model: (json['model'] as String?) ?? 'gpt-4o-mini',
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
      maxTokens: (json['maxTokens'] as num?)?.toInt() ?? 1024,
      timeoutSeconds: (json['timeoutSeconds'] as num?)?.toInt() ?? 60,
      streamEnabled: (json['streamEnabled'] as bool?) ?? true,
      toolsEnabled: (json['toolsEnabled'] as bool?) ?? true,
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
