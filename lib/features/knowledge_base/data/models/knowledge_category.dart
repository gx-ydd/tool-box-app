import '../../../../core/utils/date_time_utils.dart';

/// 知识分类（邻接表结构，支持多级）。
class KnowledgeCategory {
  const KnowledgeCategory({
    required this.id,
    required this.name,
    required this.normalizedName,
    required this.sortOrder,
    required this.isSystem,
    required this.isEnabled,
    required this.createdAt,
    required this.updatedAt,
    this.parentId,
    this.description,
    this.iconKey,
    this.color,
  });

  /// 固定兜底分类。
  static const String otherId = 'other';

  final String id;
  final String? parentId;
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

  bool get isRoot => parentId == null;

  bool get isOther => id == otherId;

  static String normalize(String name) =>
      name.replaceAll(RegExp(r'\s+'), '').toLowerCase();

  KnowledgeCategory copyWith({
    String? Function()? parentId,
    String? name,
    String? normalizedName,
    String? Function()? description,
    String? Function()? iconKey,
    String? Function()? color,
    int? sortOrder,
    bool? isEnabled,
    DateTime? updatedAt,
  }) {
    return KnowledgeCategory(
      id: id,
      parentId: parentId != null ? parentId() : this.parentId,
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

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'parent_id': parentId,
    'name': name,
    'normalized_name': normalizedName,
    'description': description,
    'icon_key': iconKey,
    'color': color,
    'sort_order': sortOrder,
    'is_system': isSystem ? 1 : 0,
    'is_enabled': isEnabled ? 1 : 0,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory KnowledgeCategory.fromMap(Map<String, Object?> map) {
    return KnowledgeCategory(
      id: map['id'] as String,
      parentId: map['parent_id'] as String?,
      name: (map['name'] as String?) ?? '',
      normalizedName: (map['normalized_name'] as String?) ?? '',
      description: map['description'] as String?,
      iconKey: map['icon_key'] as String?,
      color: map['color'] as String?,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      isSystem: (map['is_system'] as int? ?? 0) == 1,
      isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}

/// 分类树节点：附带层级、子分类数量与文档数量。
class KnowledgeCategoryNode {
  const KnowledgeCategoryNode({
    required this.category,
    required this.depth,
    this.children = const <KnowledgeCategoryNode>[],
    this.documentCount = 0,
    this.totalDocumentCount = 0,
  });

  final KnowledgeCategory category;

  /// 层级，根分类为 1。
  final int depth;

  final List<KnowledgeCategoryNode> children;

  /// 直属文档数量。
  final int documentCount;

  /// 含子分类的文档总量。
  final int totalDocumentCount;

  int get childCount => children.length;

  bool get hasChildren => children.isNotEmpty;

  KnowledgeCategoryNode copyWith({
    List<KnowledgeCategoryNode>? children,
    int? documentCount,
    int? totalDocumentCount,
  }) {
    return KnowledgeCategoryNode(
      category: category,
      depth: depth,
      children: children ?? this.children,
      documentCount: documentCount ?? this.documentCount,
      totalDocumentCount: totalDocumentCount ?? this.totalDocumentCount,
    );
  }
}

/// 分类计数（来自聚合查询，不持久化计数字段）。
class KnowledgeCategoryCount {
  const KnowledgeCategoryCount({
    required this.categoryId,
    required this.documentCount,
  });

  final String categoryId;
  final int documentCount;
}
