import '../../../../core/utils/id_utils.dart';
import 'asset_type.dart';

/// OCR / AI 识别得到的资产草稿。
///
/// 草稿与正式 [Asset] 分离：草稿允许字段缺失、带有识别警告，
/// 只有用户在预览页确认后才写入正式资产表。
class AssetDraft {
  const AssetDraft({
    required this.localId,
    required this.name,
    required this.assetType,
    this.provider,
    this.accountKey = '',
    this.externalId,
    this.region,
    this.publicIp,
    this.privateIp,
    this.billingType,
    this.expiresAt,
    this.advanceReminderDays = 7,
    this.attributes = const <String, dynamic>{},
    this.warnings = const <String>[],
    this.sourceRows = const <String>[],
    this.selected = true,
  });

  /// 仅用于界面列表 Key 与选择状态，不写入数据库。
  final String localId;
  final String name;
  final AssetType assetType;
  final String? provider;
  final String accountKey;
  final String? externalId;
  final String? region;
  final String? publicIp;
  final String? privateIp;
  final String? billingType;
  final DateTime? expiresAt;
  final int advanceReminderDays;
  final Map<String, dynamic> attributes;

  /// 需要用户复核的原因，例如「实例 ID 未在识别文本中出现」。
  final List<String> warnings;

  /// 该资产对应的原始 OCR 文本行，便于用户核对来源。
  final List<String> sourceRows;

  /// 导入时是否被勾选。
  final bool selected;

  String get displayName => name.trim().isEmpty ? '未命名资产' : name.trim();

  /// 是否必须人工复核：缺少名称 / 云主机缺少实例 ID / 存在识别警告。
  bool get needsReview {
    if (name.trim().isEmpty) return true;
    if (warnings.isNotEmpty) return true;
    if (assetType == AssetType.cloudServer &&
        (externalId == null || externalId!.trim().isEmpty)) {
      return true;
    }
    return false;
  }

  bool get canImport => name.trim().isNotEmpty;

  AssetDraft copyWith({
    String? name,
    AssetType? assetType,
    String? Function()? provider,
    String? accountKey,
    String? Function()? externalId,
    String? Function()? region,
    String? Function()? publicIp,
    String? Function()? privateIp,
    String? Function()? billingType,
    DateTime? Function()? expiresAt,
    int? advanceReminderDays,
    Map<String, dynamic>? attributes,
    List<String>? warnings,
    List<String>? sourceRows,
    bool? selected,
  }) {
    return AssetDraft(
      localId: localId,
      name: name ?? this.name,
      assetType: assetType ?? this.assetType,
      provider: provider != null ? provider() : this.provider,
      accountKey: accountKey ?? this.accountKey,
      externalId: externalId != null ? externalId() : this.externalId,
      region: region != null ? region() : this.region,
      publicIp: publicIp != null ? publicIp() : this.publicIp,
      privateIp: privateIp != null ? privateIp() : this.privateIp,
      billingType: billingType != null ? billingType() : this.billingType,
      expiresAt: expiresAt != null ? expiresAt() : this.expiresAt,
      advanceReminderDays: advanceReminderDays ?? this.advanceReminderDays,
      attributes: attributes ?? this.attributes,
      warnings: warnings ?? this.warnings,
      sourceRows: sourceRows ?? this.sourceRows,
      selected: selected ?? this.selected,
    );
  }

  /// 追加一条警告，已存在时不重复添加。
  AssetDraft withWarning(String warning) {
    if (warnings.contains(warning)) return this;
    return copyWith(warnings: <String>[...warnings, warning]);
  }

  /// 从 AI 返回的单个资产 JSON 构造草稿。
  ///
  /// 解析坚持「宁缺勿造」：类型不合法回退 [AssetType.other]，
  /// 日期无法解析时置空并给出警告，绝不用当前时间伪造到期时间。
  factory AssetDraft.fromAiJson(Map<String, dynamic> json) {
    final warnings = <String>[];
    final rawType = json['asset_type'];
    final assetType = AssetType.fromWire(rawType is String ? rawType : null);
    if (rawType is String &&
        rawType.isNotEmpty &&
        assetType == AssetType.other &&
        rawType != AssetType.other.wire) {
      warnings.add('未识别的资产类型「$rawType」，已归类为其他资产');
    }

    final expiresRaw = json['expires_at'];
    DateTime? expiresAt;
    if (expiresRaw is String && expiresRaw.trim().isNotEmpty) {
      expiresAt = parseFlexibleDate(expiresRaw);
      if (expiresAt == null) {
        warnings.add('到期时间「$expiresRaw」无法解析，请手动填写');
      }
    }

    final attributes = <String, dynamic>{};
    final rawAttributes = json['attributes'];
    if (rawAttributes is Map) {
      rawAttributes.forEach((key, value) {
        if (key is String && value != null) attributes[key] = value;
      });
    }

    return AssetDraft(
      localId: IdUtils.next(),
      name: _asString(json['name']) ?? '',
      assetType: assetType,
      provider: _asString(json['provider']),
      accountKey: _asString(json['account_key']) ?? '',
      externalId: _asString(json['external_id']),
      region: _asString(json['region']),
      publicIp: _asString(json['public_ip']),
      privateIp: _asString(json['private_ip']),
      billingType: _asString(json['billing_type']),
      expiresAt: expiresAt,
      advanceReminderDays:
          (json['advance_reminder_days'] as num?)?.toInt() ?? 7,
      attributes: attributes,
      warnings: <String>[...warnings, ..._asStringList(json['warnings'])],
      // 兼容 AI 返回的 source_row_id（单数，V2 紧凑格式）与 source_rows（复数，旧格式）。
      sourceRows: <String>[
        ..._asStringList(json['source_rows']),
        if (_asString(json['source_row_id']) case final String rowId) rowId,
      ],
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'name': name,
      'asset_type': assetType.wire,
      'provider': provider,
      'account_key': accountKey,
      'external_id': externalId,
      'region': region,
      'public_ip': publicIp,
      'private_ip': privateIp,
      'billing_type': billingType,
      'expires_at': expiresAt?.toIso8601String(),
      'advance_reminder_days': advanceReminderDays,
      'attributes': attributes,
      'warnings': warnings,
      'source_rows': sourceRows,
    };
  }

  static String? _asString(Object? value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (value is num) return value.toString();
    return null;
  }

  static List<String> _asStringList(Object? value) {
    if (value is! List) return const <String>[];
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  /// 解析 `2027-03-01`、`2027/03/01`、`2027-03-01T09:00:00Z` 等常见形式。
  static DateTime? parseFlexibleDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) return iso.toLocal();

    final match = RegExp(
      r'^(\d{4})[-/年.](\d{1,2})[-/月.](\d{1,2})日?',
    ).firstMatch(text);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    // 拒绝 2 月 30 日这类自动进位的「假日期」。
    if (date.month != month || date.day != day) return null;
    return date;
  }
}
