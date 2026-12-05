/// 工作台功能分组。
enum FeatureGroup {
  operations('operations', '运维管理'),
  security('security', '安全工具'),
  network('network', '网络工具'),
  development('development', '开发工具');

  const FeatureGroup(this.id, this.label);

  final String id;
  final String label;
}

/// 功能模块描述。
///
/// 模块定义通过代码注册（不落库），数据库只保存用户偏好：
/// 收藏、排序、隐藏。新增工具时只需在此声明，无需修改工作台页面。
class FeatureDescriptor {
  const FeatureDescriptor({
    required this.moduleId,
    required this.name,
    required this.description,
    required this.iconKey,
    required this.group,
    required this.route,
    required this.sortOrder,
    this.requiresNetwork = false,
    this.requiresAuthentication = false,
    this.isSensitive = false,
    this.supportsFavorite = true,
    this.isEnabled = true,
    this.isCore = false,
    this.keywords = const <String>[],
  });

  /// 模块唯一标识（稳定英文标识，禁止使用中文名称）。
  final String moduleId;

  final String name;
  final String description;

  /// 图标标识，由展示层映射为具体图标。
  final String iconKey;

  final FeatureGroup group;

  /// 模块路由。
  final String route;

  /// 默认排序。
  final int sortOrder;

  /// 是否需要网络；离线不可用时由 UI 提示。
  final bool requiresNetwork;

  /// 是否需要身份验证（例如 MFA）。
  final bool requiresAuthentication;

  /// 是否属于敏感模块：不展示动态验证码，不允许 AI 采集上下文。
  final bool isSensitive;

  /// 是否允许收藏。
  final bool supportsFavorite;

  final bool isEnabled;

  /// 核心入口：不允许被全部隐藏。
  final bool isCore;

  /// 工作台搜索的附加关键词。
  final List<String> keywords;
}

/// 带用户偏好的功能条目。
class FeatureEntry {
  const FeatureEntry({
    required this.descriptor,
    this.isFavorite = false,
    this.favoriteOrder = 0,
    this.isHidden = false,
    this.userSortOrder,
    this.usageCount = 0,
    this.lastUsedAt,
  });

  final FeatureDescriptor descriptor;
  final bool isFavorite;
  final int favoriteOrder;
  final bool isHidden;
  final int? userSortOrder;
  final int usageCount;
  final DateTime? lastUsedAt;

  String get moduleId => descriptor.moduleId;

  /// 仅在支持收藏的模块上展示收藏态。
  bool get canFavorite => descriptor.supportsFavorite;

  FeatureEntry copyWith({
    bool? isFavorite,
    int? favoriteOrder,
    bool? isHidden,
    int? Function()? userSortOrder,
    int? usageCount,
    DateTime? Function()? lastUsedAt,
  }) {
    return FeatureEntry(
      descriptor: descriptor,
      isFavorite: isFavorite ?? this.isFavorite,
      favoriteOrder: favoriteOrder ?? this.favoriteOrder,
      isHidden: isHidden ?? this.isHidden,
      userSortOrder: userSortOrder != null
          ? userSortOrder()
          : this.userSortOrder,
      usageCount: usageCount ?? this.usageCount,
      lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
    );
  }
}
