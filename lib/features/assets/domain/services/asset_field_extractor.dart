import 'dart:io';

import '../../../../core/models/ocr_result.dart';
import '../../../../core/utils/ocr_layout_parser.dart';

/// 本地规则从 OCR 文本中提取到的线索。
///
/// 这些结果不直接写库，用途有两个：
/// 1. 作为 AI 的辅助输入，减少模型「看错数字」；
/// 2. 校验 AI 返回值是否真的出现在原文中。
class AssetRuleHints {
  const AssetRuleHints({
    this.ipv4 = const <String>[],
    this.externalIds = const <String>[],
    this.dates = const <String>[],
    this.expiringDates = const <String>[],
    this.provider,
    this.billingType,
    this.specs = const <String>[],
  });

  final List<String> ipv4;
  final List<String> externalIds;
  final List<String> dates;

  /// 出现在「到期」「过期」「有效期至」等关键词附近的日期。
  final List<String> expiringDates;

  final String? provider;
  final String? billingType;

  /// CPU、内存等规格描述，例如 `2核4G`。
  final List<String> specs;

  bool get isEmpty =>
      ipv4.isEmpty &&
      externalIds.isEmpty &&
      dates.isEmpty &&
      provider == null &&
      billingType == null &&
      specs.isEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'ipv4': ipv4,
      'external_ids': externalIds,
      'dates': dates,
      'expiring_dates': expiringDates,
      'provider': provider,
      'billing_type': billingType,
      'specs': specs,
    };
  }
}

/// IT 资产字段的本地规则提取器。
///
/// 定位：**辅助**而非替代 AI。实例 ID、IP、日期这类结构化字段用正则更稳，
/// 资产类型、字段对应关系仍交给模型判断。
class AssetFieldExtractor {
  const AssetFieldExtractor();

  static final RegExp _ipv4Pattern = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
  static final RegExp _datePattern = RegExp(
    r'(\d{4})\s*[-/年.]\s*(\d{1,2})\s*[-/月.]\s*(\d{1,2})\s*日?',
  );
  static final RegExp _specPattern = RegExp(
    r'\d+\s*核(?:\s*\d+\s*(?:GB|G|MB))?',
    caseSensitive: false,
  );

  /// 云厂商关键词，命中即作为线索（AI 仍可给出不同结论）。
  static const Map<String, String> _providerKeywords = <String, String>{
    '阿里云': 'aliyun',
    'aliyun': 'aliyun',
    '腾讯云': 'tencentcloud',
    'tencent': 'tencentcloud',
    '华为云': 'huaweicloud',
    'huawei': 'huaweicloud',
    '百度智能云': 'baiducloud',
    'aws': 'aws',
    'amazon': 'aws',
    'azure': 'azure',
    '火山引擎': 'volcengine',
    'volcengine': 'volcengine',
  };

  static const Map<String, String> _billingKeywords = <String, String>{
    '包年包月': '包年包月',
    '按量付费': '按量付费',
    '按量计费': '按量付费',
    '抢占式': '抢占式实例',
    'spot': '抢占式实例',
  };

  /// 从完整识别结果（含视觉行）提取线索。
  AssetRuleHints extract(OcrResult result, {List<OcrRow> rows = const []}) {
    final text = StringBuffer(result.rawText);
    for (final row in rows) {
      text.writeln(row.text);
    }
    return extractFromText(text.toString());
  }

  AssetRuleHints extractFromText(String text) {
    final source = text;
    final lower = source.toLowerCase();

    final provider = _firstMatch(_providerKeywords, lower);
    final billing = _firstMatch(_billingKeywords, lower);

    return AssetRuleHints(
      ipv4: extractIpv4(source),
      externalIds: extractExternalIds(source),
      dates: extractDates(source),
      expiringDates: extractExpiringDates(source),
      provider: provider,
      billingType: billing,
      specs: _specPattern
          .allMatches(source)
          .map((match) => match.group(0)!.replaceAll(RegExp(r'\s+'), ''))
          .toSet()
          .toList(growable: false),
    );
  }

  /// 提取合法 IPv4 地址（过滤 999.1.1.1 这类非法值）。
  static List<String> extractIpv4(String text) {
    return _ipv4Pattern
        .allMatches(text)
        .map((match) => match.group(0)!)
        .where((value) {
          final address = InternetAddress.tryParse(value);
          return address?.type == InternetAddressType.IPv4;
        })
        .toSet()
        .toList(growable: false);
  }

  /// 提取云平台实例 ID，例如阿里云 `i-bp1abc123`、腾讯云 `ins-abc123`。
  static List<String> extractExternalIds(String text) {
    final patterns = <RegExp>[
      RegExp(r'\bi-[a-zA-Z0-9]{4,}\b'),
      RegExp(r'\bins-[a-zA-Z0-9]{4,}\b'),
      RegExp(r'\blhins-[a-zA-Z0-9]{4,}\b'),
      RegExp(r'\b(?:vol|eip|disk|bucket)-[a-zA-Z0-9]{4,}\b'),
      RegExp(r'\bi-[a-zA-Z0-9]{4,}\b', caseSensitive: false),
    ];
    final result = <String>{};
    for (final pattern in patterns) {
      for (final match in pattern.allMatches(text)) {
        result.add(match.group(0)!);
      }
    }
    return result.toList(growable: false);
  }

  /// 提取并归一化为 `yyyy-MM-dd`。
  static List<String> extractDates(String text) {
    final result = <String>{};
    for (final match in _datePattern.allMatches(text)) {
      final normalized = _normalizeDate(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
      if (normalized != null) result.add(normalized);
    }
    return result.toList(growable: false);
  }

  /// 只保留「到期」关键词附近的日期，作为到期时间候选。
  static List<String> extractExpiringDates(String text) {
    const keywords = <String>['到期', '过期', '有效期至', '截止', 'expire'];
    final lines = text.split(RegExp(r'[\n\r]'));
    final result = <String>{};
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (!keywords.any(lower.contains)) continue;
      result.addAll(extractDates(line));
    }
    return result.toList(growable: false);
  }

  static String? _firstMatch(Map<String, String> dictionary, String lower) {
    for (final entry in dictionary.entries) {
      if (lower.contains(entry.key.toLowerCase())) return entry.value;
    }
    return null;
  }

  static String? _normalizeDate(int year, int month, int day) {
    if (year < 1990 || year > 2200) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.month != month || date.day != day) return null;
    final mm = month.toString().padLeft(2, '0');
    final dd = day.toString().padLeft(2, '0');
    return '$year-$mm-$dd';
  }
}
