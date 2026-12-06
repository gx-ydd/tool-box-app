import '../../../../core/utils/date_time_utils.dart';
import 'mfa_category.dart';

/// MFA 账号元数据。
///
/// 安全约定：
/// - 本对象**不包含**密钥与动态验证码；
/// - [secretRef] 只是平台安全存储中的引用键；
/// - 禁止把 otpauth URI、二维码原文写入该对象或数据库。
class MfaAccount {
  const MfaAccount({
    required this.id,
    required this.categoryId,
    required this.accountName,
    required this.displayName,
    required this.secretRef,
    required this.createdAt,
    required this.updatedAt,
    this.issuer = '',
    this.algorithm = MfaAlgorithm.sha1,
    this.digits = 6,
    this.periodSeconds = 30,
    this.iconKey,
    this.color,
    this.notes,
    this.isFavorite = false,
    this.sortOrder = 0,
    this.sourceType = MfaSourceType.manual,
    this.storageStatus = MfaStorageStatus.pending,
    this.lastUsedAt,
  });

  final String id;
  final String categoryId;
  final String issuer;
  final String accountName;
  final String displayName;

  /// 安全存储引用，形如 `mfa.secret.v1.{uuid}`。
  final String secretRef;

  final MfaAlgorithm algorithm;
  final int digits;
  final int periodSeconds;
  final String? iconKey;
  final String? color;

  /// 非敏感备注。
  final String? notes;

  final bool isFavorite;
  final int sortOrder;
  final MfaSourceType sourceType;
  final MfaStorageStatus storageStatus;
  final DateTime? lastUsedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 安全存储键名：与 secretRef 保持一致，禁止自行拼接其他格式。
  String get storageKey => secretRef;

  /// 服务商展示名：优先 issuer，其次账号名。
  String get serviceLabel {
    final value = issuer.trim();
    if (value.isNotEmpty) return value;
    return displayName.isEmpty ? accountName : displayName;
  }

  bool get canGenerateCode => storageStatus.canGenerateCode;

  MfaAccount copyWith({
    String? categoryId,
    String? issuer,
    String? accountName,
    String? displayName,
    String? secretRef,
    MfaAlgorithm? algorithm,
    int? digits,
    int? periodSeconds,
    String? Function()? iconKey,
    String? Function()? color,
    String? Function()? notes,
    bool? isFavorite,
    int? sortOrder,
    MfaSourceType? sourceType,
    MfaStorageStatus? storageStatus,
    DateTime? Function()? lastUsedAt,
    DateTime? updatedAt,
  }) {
    return MfaAccount(
      id: id,
      categoryId: categoryId ?? this.categoryId,
      issuer: issuer ?? this.issuer,
      accountName: accountName ?? this.accountName,
      displayName: displayName ?? this.displayName,
      secretRef: secretRef ?? this.secretRef,
      algorithm: algorithm ?? this.algorithm,
      digits: digits ?? this.digits,
      periodSeconds: periodSeconds ?? this.periodSeconds,
      iconKey: iconKey != null ? iconKey() : this.iconKey,
      color: color != null ? color() : this.color,
      notes: notes != null ? notes() : this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      sortOrder: sortOrder ?? this.sortOrder,
      sourceType: sourceType ?? this.sourceType,
      storageStatus: storageStatus ?? this.storageStatus,
      lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'category_id': categoryId,
    'issuer': issuer,
    'account_name': accountName,
    'display_name': displayName,
    'secret_ref': secretRef,
    'otp_type': 'totp',
    'algorithm': algorithm.wire,
    'digits': digits,
    'period_seconds': periodSeconds,
    'icon_key': iconKey,
    'color': color,
    'notes': notes,
    'is_favorite': isFavorite ? 1 : 0,
    'sort_order': sortOrder,
    'source_type': sourceType.wire,
    'storage_status': storageStatus.wire,
    'last_used_at': lastUsedAt == null
        ? null
        : DateTimeUtils.toUtcMs(lastUsedAt!),
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory MfaAccount.fromMap(Map<String, Object?> map) {
    final lastUsedAt = map['last_used_at'] as int?;
    return MfaAccount(
      id: map['id'] as String,
      categoryId: (map['category_id'] as String?) ?? MfaCategory.otherId,
      issuer: (map['issuer'] as String?) ?? '',
      accountName: (map['account_name'] as String?) ?? '',
      displayName: (map['display_name'] as String?) ?? '',
      secretRef: (map['secret_ref'] as String?) ?? '',
      algorithm: MfaAlgorithm.fromWire(map['algorithm'] as String?),
      digits: (map['digits'] as int?) ?? 6,
      periodSeconds: (map['period_seconds'] as int?) ?? 30,
      iconKey: map['icon_key'] as String?,
      color: map['color'] as String?,
      notes: map['notes'] as String?,
      isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      sourceType: MfaSourceType.fromWire(map['source_type'] as String?),
      storageStatus: MfaStorageStatus.fromWire(
        map['storage_status'] as String?,
      ),
      lastUsedAt: lastUsedAt == null
          ? null
          : DateTimeUtils.fromUtcMs(lastUsedAt),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}
