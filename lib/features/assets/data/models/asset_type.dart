/// IT 资产类型。
///
/// `wire` 为写入数据库的稳定标识，禁止用中文名称作为关联字段。
/// 续费类资产通过 [renewalCategoryId] 映射到任务分类，用于自动生成提醒任务；
/// 无法确定分类的资产返回 `null`，由用户手动选择。
enum AssetType {
  cloudServer(
    wire: 'cloud_server',
    label: '云服务器',
    renewalCategoryId: 'server_renewal',
  ),
  physicalServer(
    wire: 'physical_server',
    label: '物理服务器',
    renewalCategoryId: 'server_renewal',
  ),
  virtualMachine(
    wire: 'virtual_machine',
    label: '虚拟机',
    renewalCategoryId: 'server_renewal',
  ),
  sslCertificate(
    wire: 'ssl_certificate',
    label: 'SSL 证书',
    renewalCategoryId: 'ssl_certificate',
  ),
  domain(wire: 'domain', label: '域名', renewalCategoryId: 'domain_renewal'),
  database(
    wire: 'database',
    label: '数据库',
    renewalCategoryId: 'cloud_resource_renewal',
  ),
  objectStorage(
    wire: 'object_storage',
    label: '对象存储',
    renewalCategoryId: 'cloud_resource_renewal',
  ),
  loadBalancer(
    wire: 'load_balancer',
    label: '负载均衡',
    renewalCategoryId: 'cloud_resource_renewal',
  ),
  cdn(wire: 'cdn', label: 'CDN', renewalCategoryId: 'cloud_resource_renewal'),
  softwareLicense(
    wire: 'software_license',
    label: '软件授权',
    renewalCategoryId: 'software_license_renewal',
  ),
  networkDevice(wire: 'network_device', label: '网络设备'),
  other(wire: 'other', label: '其他资产');

  const AssetType({
    required this.wire,
    required this.label,
    this.renewalCategoryId,
  });

  final String wire;
  final String label;

  /// 生成续费/更换提醒时使用的任务分类 ID。
  final String? renewalCategoryId;

  /// 是否属于「有明确到期时间、需要续费或更换」的资产类型。
  bool get supportsRenewal => renewalCategoryId != null;

  static AssetType fromWire(String? wire) {
    for (final type in AssetType.values) {
      if (type.wire == wire) return type;
    }
    return AssetType.other;
  }

  /// 供 AI 提示词使用的候选类型清单。
  static List<String> get wireValues =>
      AssetType.values.map((item) => item.wire).toList(growable: false);

  static List<AssetType> get renewalTypes => AssetType.values
      .where((item) => item.supportsRenewal)
      .toList(growable: false);
}
