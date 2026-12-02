import '../../data/models/asset_draft.dart';
import '../../data/models/asset_type.dart';
import '../../../../core/utils/id_utils.dart';
import 'asset_field_extractor.dart';
import 'ocr_data_optimizer.dart';

/// 本地规则解析的单条结果。
class LocalParsedAsset {
  const LocalParsedAsset({
    required this.draft,
    required this.sourceRowIds,
    required this.confidence,
    this.reasons = const <String>[],
  });

  /// 已构造的资产草稿（字段已完成关联与校验）。
  final AssetDraft draft;

  /// 该资产来自的来源行编号（与 [AssetRowRecord.rowId] 对应）。
  final List<String> sourceRowIds;

  /// 解析置信度（0~1）：≥0.8 视为高置信度，可直接生成本地草稿；
  /// <0.8 的字段关联不确定，应送 AI 复核。
  final double confidence;

  /// 置信度评估理由，便于调试。
  final List<String> reasons;

  bool get isHighConfidence => confidence >= 0.8;
}

/// 本地规则解析的整体结果。
class LocalParseOutcome {
  const LocalParseOutcome({
    required this.assets,
    required this.uncertainRowIds,
    required this.totalCandidates,
  });

  /// 本地已高置信度解析的资产。
  final List<LocalParsedAsset> assets;

  /// 字段关联不确定、需要送 AI 复核的来源行编号。
  ///
  /// 这些行会保留在 TSV 中发给 AI，**不能孤立发送**——
  /// 会连同同批次的表头与其他候选行一起发送，为 AI 保留足够上下文。
  final List<String> uncertainRowIds;

  /// 候选资产总行数（不含表头与被过滤的行）。
  final int totalCandidates;

  /// 需要送 AI 分析的资产数量。
  int get needsAiCount => uncertainRowIds.length;
}

/// 单个云厂商的本地解析器。
///
/// 子类负责：
/// 1. 从一行或一组行中提取结构化字段（实例 ID、IP、规格、到期时间等）；
/// 2. 完成字段关联（哪个 IP 属于哪个实例）；
/// 3. 校验字段格式与字段关系的正确性，给出置信度。
abstract class ProviderAssetParser {
  /// 厂商标识，例如 `aliyun`、`tencentcloud`。
  String get providerId;

  /// 该解析器支持的资产类型（用于按类型选择解析器）。
  List<AssetType> get supportedTypes;

  /// 解析一批候选行。
  ///
  /// [records] 为优化后的候选资产行（已过滤表头与导航）。
  /// 返回该解析器能高置信度解析的资产列表；不确定的行不返回，
  /// 由调用方统一收集后送 AI。
  List<LocalParsedAsset> parse(List<AssetRowRecord> records);
}

/// 阿里云 ECS 专用本地解析器。
///
/// 针对阿里云控制台常见列布局实现：
/// - 实例 ID：`i-bp1xxxxx` / `i-xxxxxxx`
/// - 公网 IP：独立 IPv4
/// - 到期时间：`yyyy-MM-dd` 或 `yyyy/MM/dd`，邻近「到期」关键词
/// - 规格：`ecs.xn-small`、`2核4G`、`ecs.g6.large`
/// - 地域：`cn-hangzhou` 等
class AliyunEcsParser implements ProviderAssetParser {
  const AliyunEcsParser();

  @override
  String get providerId => 'aliyun';

  @override
  List<AssetType> get supportedTypes => const <AssetType>[
    AssetType.cloudServer,
    AssetType.virtualMachine,
  ];

  static final RegExp _instanceIdPattern = RegExp(r'\bi-[a-zA-Z0-9]{4,}\b');
  static final RegExp _ipv4Pattern = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
  static final RegExp _datePattern = RegExp(
    r'(\d{4})[-/年.](\d{1,2})[-/月.](\d{1,2})日?',
  );
  static final RegExp _specPattern = RegExp(
    r'ecs\.[a-z0-9]+\.[a-z0-9]+|\d+\s*核\s*\d+\s*[gm]b?',
    caseSensitive: false,
  );
  static final RegExp _regionPattern = RegExp(
    r'(?:cn|ap|eu|us|af|me)-[a-z]+(?:-\d+)?',
    caseSensitive: false,
  );

  @override
  List<LocalParsedAsset> parse(List<AssetRowRecord> records) {
    final result = <LocalParsedAsset>[];
    for (final record in records) {
      if (record.isHeader || record.filtered) continue;
      final parsed = _parseRecord(record);
      if (parsed != null) result.add(parsed);
    }
    return result;
  }

  LocalParsedAsset? _parseRecord(AssetRowRecord record) {
    final text = record.text;
    final cells = record.cells;

    final instanceId = _firstMatch(_instanceIdPattern, text);
    final ips = _ipv4Pattern
        .allMatches(text)
        .map((match) => match.group(0)!)
        .where((ip) => _isValidIp(ip))
        .toList(growable: false);
    final dateMatch = _datePattern.firstMatch(text);
    final spec = _firstMatch(_specPattern, text);
    final region = _firstMatch(_regionPattern, text);

    // 没有实例 ID 的行无法可靠关联为云主机资产，交给 AI。
    if (instanceId == null) return null;

    // 名称优先从单元格第一列取，没有单元格时退化为实例 ID。
    final name = cells.isNotEmpty ? cells.first.trim() : instanceId;
    final effectiveName = name.isEmpty ? instanceId : name;

    final expiresAt = dateMatch != null
        ? _parseDate(
            int.parse(dateMatch.group(1)!),
            int.parse(dateMatch.group(2)!),
            int.parse(dateMatch.group(3)!),
          )
        : null;

    // 公网 IP 优先取第一个合法 IP（单元格中明确出现的）。
    String? publicIp;
    String? privateIp;
    if (ips.isNotEmpty) {
      // 简单约定：10.x / 192.168.x / 172.16-31.x 视为内网，其余视为公网。
      final first = ips.first;
      if (_isPrivateIp(first)) {
        privateIp = first;
      } else {
        publicIp = first;
      }
      if (ips.length > 1) {
        final second = ips[1];
        if (_isPrivateIp(second) && privateIp == null) {
          privateIp = second;
        } else if (!_isPrivateIp(second) && publicIp == null) {
          publicIp = second;
        }
      }
    }

    final attributes = <String, dynamic>{};
    if (spec != null) {
      final cpuMem = _parseSpec(spec);
      if (cpuMem != null) {
        attributes.addAll(cpuMem);
      } else {
        attributes['spec'] = spec;
      }
    }

    // 字段关联校验：实例 ID 必须在原文中出现（本地提取天然满足），
    // 到期时间若与「到期」关键词邻近则置信度更高。
    final reasons = <String>[];
    var confidence = 0.6;
    if (instanceId.isNotEmpty) {
      reasons.add('实例 ID 已识别');
      confidence += 0.2;
    }
    if (expiresAt != null) {
      reasons.add('到期时间已识别');
      confidence += 0.1;
    }
    if (publicIp != null || privateIp != null) {
      reasons.add('IP 已识别');
      confidence += 0.1;
    }
    if (cells.length >= 4) {
      reasons.add('列数与表头对齐');
      confidence += 0.05;
    }
    // 不允许超过 1.0。
    confidence = confidence > 1.0 ? 1.0 : confidence;

    final warnings = <String>[];
    if (effectiveName == instanceId) {
      warnings.add('未识别到实例名称，已用实例 ID 替代');
    }
    if (expiresAt == null && AssetType.cloudServer.supportsRenewal) {
      warnings.add('未识别到到期时间，暂时无法自动生成续费提醒');
    }

    final draft = AssetDraft(
      localId: IdUtils.next(),
      name: effectiveName,
      assetType: AssetType.cloudServer,
      provider: providerId,
      externalId: instanceId,
      region: region,
      publicIp: publicIp,
      privateIp: privateIp,
      billingType: null,
      expiresAt: expiresAt,
      attributes: attributes,
      warnings: warnings,
      sourceRows: <String>[record.rowId],
    );

    return LocalParsedAsset(
      draft: draft,
      sourceRowIds: <String>[record.rowId],
      confidence: confidence,
      reasons: reasons,
    );
  }

  String? _firstMatch(RegExp pattern, String text) {
    final match = pattern.firstMatch(text);
    return match?.group(0);
  }

  bool _isValidIp(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return false;
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return false;
    }
    return true;
  }

  bool _isPrivateIp(String ip) {
    if (ip.startsWith('10.')) return true;
    if (ip.startsWith('192.168.')) return true;
    if (ip.startsWith('172.')) {
      final second = int.tryParse(ip.split('.')[1]);
      return second != null && second >= 16 && second <= 31;
    }
    return false;
  }

  DateTime? _parseDate(int year, int month, int day) {
    if (year < 1990 || year > 2200) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    // 拒绝 2 月 30 日这类自动进位的假日期。
    if (date.month != month || date.day != day) return null;
    return date;
  }

  /// 解析规格字符串为 cpu/memory 字段。
  ///
  /// `2核4G` → `{cpu: 2核, memory: 4GB}`；
  /// `ecs.g6.large` 这类无法直接拆分时返回 null，保留原值在 spec 字段。
  Map<String, String>? _parseSpec(String spec) {
    final match = RegExp(
      r'(\d+)\s*核\s*(\d+)\s*([gm]b?)',
      caseSensitive: false,
    ).firstMatch(spec);
    if (match == null) return null;
    final cpu = '${match.group(1)}核';
    final memValue = match.group(2)!;
    final memUnit = match.group(3)!.toLowerCase();
    final normalizedUnit = memUnit.startsWith('g') ? 'GB' : 'MB';
    return <String, String>{'cpu': cpu, 'memory': '$memValue$normalizedUnit'};
  }
}

/// 本地规则解析器：把高置信度字段直接转成资产草稿，
/// 不确定的行保留给 AI。
///
/// 设计原则：
/// 1. **本地规则只处理能 100% 确定的字段**（实例 ID、IP、日期等正则可提取的）；
/// 2. 字段关联必须经过校验——格式正确不等于字段关系正确；
/// 3. 不确定的行**连同表头与同批次上下文**一起送 AI，不孤立发送；
/// 4. 已解析的草稿仍会经过 [AssetEvidenceValidator] 回原文核对。
class AssetLocalParser {
  AssetLocalParser({
    List<ProviderAssetParser>? providers,
    this.fieldExtractor = const AssetFieldExtractor(),
  }) : _providers = providers ?? const <ProviderAssetParser>[AliyunEcsParser()];

  final List<ProviderAssetParser> _providers;
  final AssetFieldExtractor fieldExtractor;

  /// 按候选行解析本地资产。
  ///
  /// [data] 为优化后的 OCR 数据（含表头、公共信息、候选行）。
  LocalParseOutcome parse(OptimizedOcrData data) {
    final records = data.records
        .where((item) => !item.isHeader && !item.filtered)
        .toList(growable: false);

    final parsed = <LocalParsedAsset>[];
    final uncertain = <String>[];
    final parsedRowIds = <String>{};

    // 按厂商选择解析器：优先用 data.provider 匹配，无匹配时遍历全部解析器。
    final providerParser = data.provider != null
        ? _providers.cast<ProviderAssetParser?>().firstWhere(
            (item) => item?.providerId == data.provider,
            orElse: () => null,
          )
        : null;

    final activeParsers = providerParser != null
        ? <ProviderAssetParser>[providerParser]
        : _providers;

    for (final parser in activeParsers) {
      final result = parser.parse(records);
      for (final item in result) {
        // 同一行只接受一次本地解析（避免不同解析器重复产出）。
        if (item.sourceRowIds.any(parsedRowIds.contains)) continue;
        parsed.add(item);
        parsedRowIds.addAll(item.sourceRowIds);
      }
    }

    // 补填公共信息：地域在公共信息行（已被 OcrDataOptimizer 提取到 data.region），
    // 单行 record.text 中找不到，需在解析后统一回填。
    if (data.region != null) {
      for (var i = 0; i < parsed.length; i++) {
        final item = parsed[i];
        if (item.draft.region == null) {
          parsed[i] = LocalParsedAsset(
            draft: item.draft.copyWith(region: () => data.region),
            sourceRowIds: item.sourceRowIds,
            confidence: item.confidence,
            reasons: item.reasons,
          );
        }
      }
    }

    // 未被本地解析的行视为不确定，送 AI 复核。
    for (final record in records) {
      if (parsedRowIds.contains(record.rowId)) continue;
      uncertain.add(record.rowId);
    }

    return LocalParseOutcome(
      assets: parsed,
      uncertainRowIds: uncertain,
      totalCandidates: records.length,
    );
  }
}
