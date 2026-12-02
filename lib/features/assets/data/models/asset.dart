import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';
import 'asset_type.dart';

/// 资产生命周期状态。
///
/// 删除采用软删除（`deleted_at`），这里只区分在册与归档，避免误删历史资产。
enum AssetStatus {
  active('active', '在册'),
  archived('archived', '已归档');

  const AssetStatus(this.wire, this.label);

  final String wire;
  final String label;

  static AssetStatus fromWire(String? wire) {
    return AssetStatus.values.firstWhere(
      (item) => item.wire == wire,
      orElse: () => AssetStatus.active,
    );
  }
}

/// IT 资产。
///
/// 设计约定：
/// - 公共字段覆盖主流云厂商的通用信息，差异化信息放入 [attributes]（JSON）；
/// - [identityKey] 由「厂商 + 账号 + 地域 + 外部实例 ID」组成，仅在存在外部 ID 时生成，
///   作为重复导入的合并依据；**不允许**只用名称或 IP 自动合并资产；
/// - [expiresAt] 为真实到期时间，与任务提醒时间相互独立。
class Asset {
  const Asset({
    required this.id,
    required this.name,
    required this.assetType,
    required this.createdAt,
    required this.updatedAt,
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
    this.identityKey,
    this.source = 'manual',
    this.status = AssetStatus.active,
    this.lastImportId,
    this.deletedAt,
  });

  final String id;
  final String name;
  final AssetType assetType;

  /// 云厂商或供应商，例如 `aliyun`、`tencentcloud`、`aws`。
  final String? provider;

  /// 归属账号标识（如阿里云账号 ID），用于区分同厂商多账号。
  final String accountKey;

  /// 云平台实例 ID，例如 `i-bp1xxxxxxxx`。
  final String? externalId;

  final String? region;
  final String? publicIp;
  final String? privateIp;
  final String? billingType;

  /// 真实到期时间（UTC），未识别到时为 `null`。
  final DateTime? expiresAt;

  /// 到期前提前提醒的天数。
  final int advanceReminderDays;

  /// 类型相关的扩展字段，例如 CPU、内存、操作系统。
  final Map<String, dynamic> attributes;

  /// 去重键，格式 `provider|account|region|externalId`。
  final String? identityKey;

  /// 数据来源：`manual` 手工录入 / `ocr` 拍照识别。
  final String source;

  final AssetStatus status;
  final String? lastImportId;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActive => status == AssetStatus.active && deletedAt == null;

  bool get hasExpiry => expiresAt != null;

  /// 距离到期天数；未设置到期时间返回 `null`，已过期返回负数。
  int? daysUntilExpiry({DateTime? now}) {
    final expires = expiresAt;
    if (expires == null) return null;
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final target = DateTime(
      expires.toLocal().year,
      expires.toLocal().month,
      expires.toLocal().day,
    );
    return target.difference(today).inDays;
  }

  /// 是否已过期（按自然日判断）。
  bool isExpired({DateTime? now}) {
    final days = daysUntilExpiry(now: now);
    return days != null && days < 0;
  }

  /// 计算去重键；没有外部实例 ID 时返回 `null`。
  static String? buildIdentityKey({
    String? provider,
    String? accountKey,
    String? region,
    String? externalId,
  }) {
    final external = externalId?.trim();
    if (external == null || external.isEmpty) return null;
    final parts = <String>[
      (provider ?? '').trim().toLowerCase(),
      (accountKey ?? '').trim().toLowerCase(),
      (region ?? '').trim().toLowerCase(),
      external.toLowerCase(),
    ];
    return parts.join('|');
  }

  Asset copyWith({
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
    String? Function()? identityKey,
    String? source,
    AssetStatus? status,
    String? Function()? lastImportId,
    DateTime? Function()? deletedAt,
    DateTime? updatedAt,
  }) {
    return Asset(
      id: id,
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
      identityKey: identityKey != null ? identityKey() : this.identityKey,
      source: source ?? this.source,
      status: status ?? this.status,
      lastImportId: lastImportId != null ? lastImportId() : this.lastImportId,
      deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'asset_type': assetType.wire,
      'provider': provider,
      'account_key': accountKey,
      'external_id': externalId,
      'region': region,
      'public_ip': publicIp,
      'private_ip': privateIp,
      'billing_type': billingType,
      'expires_at': expiresAt == null
          ? null
          : DateTimeUtils.toUtcMs(expiresAt!),
      'advance_reminder_days': advanceReminderDays,
      'attributes_json': jsonEncode(attributes),
      'identity_key': identityKey,
      'source': source,
      'status': status.wire,
      'last_import_id': lastImportId,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'updated_at': DateTimeUtils.toUtcMs(updatedAt),
      'deleted_at': deletedAt == null
          ? null
          : DateTimeUtils.toUtcMs(deletedAt!),
    };
  }

  factory Asset.fromMap(Map<String, Object?> map) {
    return Asset(
      id: map['id'] as String,
      name: map['name'] as String,
      assetType: AssetType.fromWire(map['asset_type'] as String?),
      provider: map['provider'] as String?,
      accountKey: (map['account_key'] as String?) ?? '',
      externalId: map['external_id'] as String?,
      region: map['region'] as String?,
      publicIp: map['public_ip'] as String?,
      privateIp: map['private_ip'] as String?,
      billingType: map['billing_type'] as String?,
      expiresAt: _parseDate(map['expires_at']),
      advanceReminderDays: (map['advance_reminder_days'] as int?) ?? 7,
      attributes: _decodeAttributes(map['attributes_json'] as String?),
      identityKey: map['identity_key'] as String?,
      source: (map['source'] as String?) ?? 'manual',
      status: AssetStatus.fromWire(map['status'] as String?),
      lastImportId: map['last_import_id'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
      deletedAt: _parseDate(map['deleted_at']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is int) return DateTimeUtils.fromUtcMs(value);
    return null;
  }

  static Map<String, dynamic> _decodeAttributes(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // 扩展字段损坏时回退为空，避免整条资产无法读取。
    }
    return const <String, dynamic>{};
  }
}
