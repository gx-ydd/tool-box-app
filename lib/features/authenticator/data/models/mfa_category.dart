/// TOTP 哈希算法。
enum MfaAlgorithm {
  sha1('SHA1', 'SHA1'),
  sha256('SHA256', 'SHA256'),
  sha512('SHA512', 'SHA512');

  const MfaAlgorithm(this.wire, this.label);

  final String wire;
  final String label;

  static MfaAlgorithm fromWire(String? value) => MfaAlgorithm.values.firstWhere(
    (item) => item.wire == (value?.toUpperCase() ?? ''),
    orElse: () => sha1,
  );
}

/// MFA 账号导入来源。
enum MfaSourceType {
  manual('manual', '手动录入'),
  cameraQr('camera_qr', '相机扫码'),
  galleryQr('gallery_qr', '相册二维码'),
  uriImport('uri_import', '链接导入'),
  encryptedBackup('encrypted_backup', '加密备份恢复');

  const MfaSourceType(this.wire, this.label);

  final String wire;
  final String label;

  static MfaSourceType fromWire(String? value) => MfaSourceType.values
      .firstWhere((item) => item.wire == value, orElse: () => manual);
}

/// 密钥与元数据的一致性状态。
///
/// SQLite 与平台安全存储无法共享事务，因此通过该状态描述跨存储操作进度。
enum MfaStorageStatus {
  /// 元数据已写入，密钥尚未确认可用。
  pending('pending', '待完成'),

  /// 元数据与密钥均可用。
  active('active', '正常'),

  /// 元数据存在但密钥缺失（换机、清除数据等）。
  missing('missing', '密钥缺失'),

  /// 正在删除。
  deleting('deleting', '删除中'),

  /// 写入或读取异常。
  error('error', '异常');

  const MfaStorageStatus(this.wire, this.label);

  final String wire;
  final String label;

  static MfaStorageStatus fromWire(String? value) => MfaStorageStatus.values
      .firstWhere((item) => item.wire == value, orElse: () => pending);

  bool get canGenerateCode => this == MfaStorageStatus.active;
}

/// MFA 账号分类。
class MfaCategory {
  const MfaCategory({
    required this.id,
    required this.name,
    required this.normalizedName,
    required this.sortOrder,
    required this.isSystem,
    required this.isEnabled,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.iconKey,
    this.color,
  });

  /// 兜底分类 ID：始终存在且不可停用。
  static const String otherId = 'mfa_other';

  final String id;
  final String name;
  final String normalizedName;
  final String? description;
  final String? iconKey;
  final String? color;
  final int sortOrder;
  final bool isSystem;
  final bool isEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isOther => id == otherId;

  /// 规范化名称：去掉空白并转小写，用于唯一性校验。
  static String normalize(String name) =>
      name.replaceAll(RegExp(r'\s+'), '').toLowerCase();

  MfaCategory copyWith({
    String? name,
    String? normalizedName,
    String? Function()? description,
    String? Function()? iconKey,
    String? Function()? color,
    int? sortOrder,
    bool? isEnabled,
    DateTime? updatedAt,
  }) {
    return MfaCategory(
      id: id,
      name: name ?? this.name,
      normalizedName: normalizedName ?? this.normalizedName,
      description: description != null ? description() : this.description,
      iconKey: iconKey != null ? iconKey() : this.iconKey,
      color: color != null ? color() : this.color,
      sortOrder: sortOrder ?? this.sortOrder,
      isSystem: isSystem,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
