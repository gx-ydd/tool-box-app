import '../../../../core/exceptions/app_exception.dart';
import '../../../ai_assistant/data/models/ai_budget_config.dart';

export '../../../ai_assistant/data/models/ai_budget_config.dart';

/// 一次 Token 估算结果。
///
/// 当前未集成模型官方 tokenizer，采用保守字符比例估算并明确标记为估算值，
/// 避免根据模型名称盲目推断容量。
class TokenEstimate {
  const TokenEstimate({
    required this.tokens,
    required this.estimated,
    required this.chars,
    required this.bytes,
  });

  /// 估算的 Token 数量。
  final int tokens;

  /// 是否为估算值（true 表示未使用官方 tokenizer）。
  final bool estimated;

  /// 对应的字符数。
  final int chars;

  /// 对应的 UTF-8 字节数。
  final int bytes;

  static const TokenEstimate zero = TokenEstimate(
    tokens: 0,
    estimated: true,
    chars: 0,
    bytes: 0,
  );

  TokenEstimate operator +(TokenEstimate other) {
    return TokenEstimate(
      tokens: tokens + other.tokens,
      estimated: estimated || other.estimated,
      chars: chars + other.chars,
      bytes: bytes + other.bytes,
    );
  }

  @override
  String toString() =>
      'TokenEstimate(tokens=$tokens${estimated ? '~' : ''}, chars=$chars, bytes=$bytes)';
}

/// AI 预算配置别名，保留旧导入路径兼容。
///
/// 实际定义已移至 [AiBudgetConfig]（ai_assistant 模块），
/// 避免反向依赖。
// typedef 已通过 export 暴露 AiBudgetConfig。

/// Token 预算服务。
///
/// 职责：
/// 1. 保守估算文本 Token 数量（中英文混排、TSV 表格）；
/// 2. 计算单批可用预算；
/// 3. 判断批次是否超限、需要拆分到几批；
/// 4. 在拆分深度耗尽时给出可操作错误，不无限拆分。
///
/// 不根据模型名称推断容量——未知模型一律用 [AiBudgetConfig.modelContextWindow]
/// 的保守默认值。
class AiTokenBudgetService {
  const AiTokenBudgetService({this.config = const AiBudgetConfig()});

  final AiBudgetConfig config;

  /// 估算一段文本的 Token 数量。
  ///
  /// 估算策略（保守偏高，确保不轻易触达上限）：
  /// - 中文按 1 字 ≈ 1.3 Token（中文常被切分为多个 Token）；
  /// - 英文/数字按 4 字符 ≈ 1 Token；
  /// - 标点与空格计入对应字符类别。
  /// 标记 `estimated = true`，提示未使用官方 tokenizer。
  TokenEstimate estimate(String text) {
    if (text.isEmpty) return TokenEstimate.zero;
    final bytes = utf8Length(text);
    var cjk = 0;
    var other = 0;
    for (final codeUnit in text.runes) {
      if (_isCjk(codeUnit)) {
        cjk++;
      } else {
        other++;
      }
    }
    final tokens = (cjk * 1.3 + other / 4).ceil();
    return TokenEstimate(
      tokens: tokens,
      estimated: true,
      chars: text.length,
      bytes: bytes,
    );
  }

  /// 估算多段文本的总 Token。
  TokenEstimate estimateAll(Iterable<String> segments) {
    var acc = TokenEstimate.zero;
    for (final segment in segments) {
      acc = acc + estimate(segment);
    }
    return acc;
  }

  /// 计算单个批次的预算占用。
  ///
  /// [systemPrompt] 系统 Prompt；
  /// [userPayload] 用户消息（TSV 数据 + 公共信息）；
  /// [schemaOverhead] 若使用 JSON Schema，schema 占用估算（默认 0）。
  BatchBudget computeBatchBudget({
    required String systemPrompt,
    required String userPayload,
    int schemaOverhead = 0,
  }) {
    final system = estimate(systemPrompt);
    final user = estimate(userPayload);
    final protocolOverhead = 256; // messages 包装、role 字段等固定开销
    final total =
        system.tokens + user.tokens + schemaOverhead + protocolOverhead;
    return BatchBudget(
      system: system,
      user: user,
      schemaOverhead: schemaOverhead,
      protocolOverhead: protocolOverhead,
      totalInput: total,
      withinBudget: total <= config.perBatchInputBudget,
      budget: config.perBatchInputBudget,
    );
  }

  /// 单批实际可用的输入预算。
  ///
  /// 取两者较小值：
  /// - `perBatchInputBudget`：单次请求输入上限（已扣协议开销 256）；
  /// - `availableInputBudget`：模型上下文扣除输出预留与安全余量后的容量。
  ///
  /// 只取其中一个都会在极端配置下超出真实上下文。
  int get batchInputBudget {
    final perBatch = config.perBatchInputBudget;
    final available = config.availableInputBudget;
    return perBatch < available ? perBatch : available;
  }

  /// 根据资产数量与单条预估 Token，计算需要的批次数。
  ///
  /// [assetCount] 资产数量；
  /// [perAssetTokens] 单条资产平均 Token（不含表头与公共信息）；
  /// [headerTokens] 表头与公共信息（Provider/Region/表头行）Token。
  int estimateBatchCount({
    required int assetCount,
    required int perAssetTokens,
    required int headerTokens,
    int systemPromptTokens = 0,
  }) {
    if (assetCount <= 0) return 0;
    final perBatchAssets = computeBatchSize(
      perAssetTokens: perAssetTokens,
      headerTokens: headerTokens,
      systemPromptTokens: systemPromptTokens,
    );
    if (perBatchAssets <= 0) return 1;
    return (assetCount / perBatchAssets).ceil();
  }

  /// 在预算约束下计算单批可容纳的资产数量。
  ///
  /// 预算必须同时覆盖：
  /// - System Prompt（每次请求都会发送，早期实现遗漏，导致实际请求超限）；
  /// - 表头与公共信息；
  /// - JSON Schema / 输出格式说明；
  /// - 协议开销与安全余量（见 [batchInputBudget]）。
  ///
  /// 同时受 [AiBudgetConfig.assetBatchMaxSize] 上限约束。
  int computeBatchSize({
    required int perAssetTokens,
    required int headerTokens,
    int systemPromptTokens = 0,
    int schemaOverheadTokens = 0,
  }) {
    if (perAssetTokens <= 0) return config.assetBatchMaxSize;
    final remaining =
        batchInputBudget -
        systemPromptTokens -
        headerTokens -
        schemaOverheadTokens;
    if (remaining <= 0) return 0;
    final byToken = remaining ~/ perAssetTokens;
    if (byToken <= 0) return 0; // 单条就超限，需进一步清理或人工复核
    return byToken < config.assetBatchMaxSize
        ? byToken
        : config.assetBatchMaxSize;
  }

  /// 单条资产数据是否仍超过预算（已无法再拆分）。
  ///
  /// 此时需进一步清理无关字段或提示人工复核，禁止无限拆分或静默丢弃。
  bool isSingleAssetOverBudget({
    required int perAssetTokens,
    required int headerTokens,
    required int systemPromptTokens,
  }) {
    final needed = systemPromptTokens + headerTokens + perAssetTokens + 256;
    return needed > config.perBatchInputBudget;
  }

  /// 校验预算配置合法性。
  void validate() {
    if (config.modelContextWindow < 4096) {
      throw const AppException(
        AppErrorType.validation,
        '模型上下文容量配置过小（< 4096），无法完成资产识别',
      );
    }
    if (config.maxOutputTokens < 512) {
      throw const AppException(
        AppErrorType.validation,
        '最大输出 Token 配置过小（< 512），AI 输出会被截断',
      );
    }
    if (config.maxInputTokens >= config.modelContextWindow) {
      throw const AppException(
        AppErrorType.validation,
        '单次最大输入 Token 不能大于等于模型上下文容量',
      );
    }
  }

  bool _isCjk(int codeUnit) {
    return (codeUnit >= 0x4E00 && codeUnit <= 0x9FFF) ||
        (codeUnit >= 0x3400 && codeUnit <= 0x4DBF) ||
        (codeUnit >= 0x3000 && codeUnit <= 0x303F) ||
        (codeUnit >= 0xFF00 && codeUnit <= 0xFFEF);
  }

  /// 计算 UTF-8 字节数（不依赖 dart:convert 避免引入额外 import）。
  static int utf8Length(String text) {
    var bytes = 0;
    for (final codeUnit in text.runes) {
      if (codeUnit <= 0x7F) {
        bytes += 1;
      } else if (codeUnit <= 0x7FF) {
        bytes += 2;
      } else if (codeUnit <= 0xFFFF) {
        bytes += 3;
      } else {
        bytes += 4;
      }
    }
    return bytes;
  }
}

/// 一次批次的预算占用详情。
class BatchBudget {
  const BatchBudget({
    required this.system,
    required this.user,
    required this.schemaOverhead,
    required this.protocolOverhead,
    required this.totalInput,
    required this.withinBudget,
    required this.budget,
  });

  final TokenEstimate system;
  final TokenEstimate user;
  final int schemaOverhead;
  final int protocolOverhead;
  final int totalInput;
  final bool withinBudget;
  final int budget;

  @override
  String toString() =>
      'BatchBudget(input=$totalInput/$budget${withinBudget ? ' ok' : ' OVER'}, '
      'system=${system.tokens}, user=${user.tokens})';
}
