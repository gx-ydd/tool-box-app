import 'knowledge_document.dart';

/// 知识库快捷范围。
enum KnowledgeScope {
  all('all', '全部知识'),
  favorites('favorites', '我的收藏'),
  recentViewed('recent_viewed', '最近阅读'),
  recentEdited('recent_edited', '最近编辑'),
  uncategorized('uncategorized', '未归类知识'),
  pinned('pinned', '置顶知识');

  const KnowledgeScope(this.wire, this.label);

  final String wire;
  final String label;
}

/// 从 URL 参数还原范围。
KnowledgeScope knowledgeScopeFromWire(String? wire) => KnowledgeScope.values
    .firstWhere((item) => item.wire == wire, orElse: () => KnowledgeScope.all);

/// 知识列表排序。
enum KnowledgeListSort {
  updatedDesc('updated_desc', '最近更新'),
  createdDesc('created_desc', '最近创建'),
  viewedDesc('viewed_desc', '最近阅读'),
  titleAsc('title_asc', '标题升序');

  const KnowledgeListSort(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeListSort fromWire(String? value) => KnowledgeListSort.values
      .firstWhere((item) => item.wire == value, orElse: () => updatedDesc);
}

/// 知识查询条件。
class KnowledgeQuery {
  const KnowledgeQuery({
    this.keyword = '',
    this.categoryId,
    this.includeDescendants = true,
    this.documentType,
    this.tagId,
    this.scope = KnowledgeScope.all,
    this.sort = KnowledgeListSort.updatedDesc,
    this.pageSize = 20,
    this.page = 0,
    this.onlyAiReadable = false,
  });

  final String keyword;

  /// 分类过滤；`null` 表示不限分类。
  final String? categoryId;

  /// 是否包含子分类下的文档。
  final bool includeDescendants;

  final KnowledgeDocumentType? documentType;
  final String? tagId;
  final KnowledgeScope scope;
  final KnowledgeListSort sort;
  final int pageSize;
  final int page;

  /// 仅返回允许 AI 读取的文档（AI 检索专用）。
  final bool onlyAiReadable;

  int get offset => page * pageSize;

  bool get hasKeyword => keyword.trim().isNotEmpty;

  KnowledgeQuery copyWith({
    String? keyword,
    String? Function()? categoryId,
    bool? includeDescendants,
    KnowledgeDocumentType? Function()? documentType,
    String? Function()? tagId,
    KnowledgeScope? scope,
    KnowledgeListSort? sort,
    int? pageSize,
    int? page,
    bool? onlyAiReadable,
  }) {
    return KnowledgeQuery(
      keyword: keyword ?? this.keyword,
      categoryId: categoryId != null ? categoryId() : this.categoryId,
      includeDescendants: includeDescendants ?? this.includeDescendants,
      documentType: documentType != null ? documentType() : this.documentType,
      tagId: tagId != null ? tagId() : this.tagId,
      scope: scope ?? this.scope,
      sort: sort ?? this.sort,
      pageSize: pageSize ?? this.pageSize,
      page: page ?? this.page,
      onlyAiReadable: onlyAiReadable ?? this.onlyAiReadable,
    );
  }
}

/// 知识库概览统计。
class KnowledgeStats {
  const KnowledgeStats({
    this.totalDocuments = 0,
    this.favoriteDocuments = 0,
    this.uncategorizedDocuments = 0,
    this.totalCategories = 0,
  });

  final int totalDocuments;
  final int favoriteDocuments;
  final int uncategorizedDocuments;
  final int totalCategories;
}
