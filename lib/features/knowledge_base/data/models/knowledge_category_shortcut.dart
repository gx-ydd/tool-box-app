import 'knowledge_category.dart';

/// 知识库首页常用分类条目。
///
/// 分类本身（名称、图标、父级）来自 `knowledge_categories`，
/// 文档数量来自聚合查询，均不持久化到快捷入口表。
class KnowledgeCategoryShortcut {
  const KnowledgeCategoryShortcut({
    required this.category,
    required this.sortOrder,
    this.parentPath = const <String>[],
    this.documentCount = 0,
    this.totalDocumentCount = 0,
    this.childCount = 0,
  });

  final KnowledgeCategory category;

  /// 首页展示顺序。
  final int sortOrder;

  /// 父分类名称链（根 → 直接父级），用于同名分类区分。
  final List<String> parentPath;

  /// 直属文档数量。
  final int documentCount;

  /// 含子分类的文档总数。
  final int totalDocumentCount;

  /// 直接子分类数量。
  final int childCount;

  /// 用于列表展示的完整路径（含自身）。
  String get fullPath => <String>[...parentPath, category.name].join(' / ');

  bool get hasParent => parentPath.isNotEmpty;
}
