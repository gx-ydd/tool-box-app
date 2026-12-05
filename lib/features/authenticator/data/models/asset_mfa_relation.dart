import '../../../../core/utils/date_time_utils.dart';

/// 资产与 MFA 账号的关系类型。
enum AssetMfaRelationType {
  login('login', '登录凭证'),
  administrator('administrator', '管理员'),
  cloudAccount('cloud_account', '云账号'),
  maintenance('maintenance', '维护'),
  other('other', '其他');

  const AssetMfaRelationType(this.wire, this.label);

  final String wire;
  final String label;

  static AssetMfaRelationType fromWire(String? value) => AssetMfaRelationType
      .values
      .firstWhere((item) => item.wire == value, orElse: () => login);
}

/// 资产与 MFA 账号关联。
///
/// 仅保存内部关联 ID，不复制资产或账号内容，更不包含密钥。
class AssetMfaRelation {
  const AssetMfaRelation({
    required this.id,
    required this.assetId,
    required this.mfaAccountId,
    required this.createdAt,
    required this.updatedAt,
    this.relationType = AssetMfaRelationType.login,
    this.description,
  });

  final String id;
  final String assetId;
  final String mfaAccountId;
  final AssetMfaRelationType relationType;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'asset_id': assetId,
    'mfa_account_id': mfaAccountId,
    'relation_type': relationType.wire,
    'description': description,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };
}
