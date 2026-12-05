import '../../../../core/database/schema_v5.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/knowledge_category_dao.dart';
import '../../data/dao/knowledge_document_dao.dart';
import '../../data/dao/knowledge_relation_dao.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';

/// 知识检索服务。
///
/// 中文检索策略：
/// - 优先使用 FTS5（trigram 分词器支持子串匹配）；
/// - FTS5 不可用时降级为参数化 `LIKE`（中英文子串均可匹配）；
/// - AI 检索必须经过主表的访问权限过滤，不能把索引结果直接交给模型。
class KnowledgeSearchService {
  KnowledgeSearchService({
    required KnowledgeDocumentDao documentDao,
    required KnowledgeCategoryDao categoryDao,
    required KnowledgeRelationDao relationDao,
  }) : _documentDao = documentDao,
       _categoryDao = categoryDao,
       _relationDao = relationDao;

  final KnowledgeDocumentDao _documentDao;
  final KnowledgeCategoryDao _categoryDao;
  final KnowledgeRelationDao _relationDao;

  /// 当前检索模式（FTS5 / LIKE），用于设置页展示。
  String get indexMode => KnowledgeFts.supported
      ? 'FTS5 (${KnowledgeFts.tokenizerHint})'
      : 'LIKE 降级';

  Future<List<KnowledgeDocument>> search(
    KnowledgeQuery query, {
    bool includeDescendants = true,
  }) async {
    List<String>? categoryIds;
    if (query.categoryId != null && query.categoryId!.isNotEmpty) {
      categoryIds = includeDescendants && query.includeDescendants
          ? await _categoryDao.descendantIds(query.categoryId!)
          : <String>[query.categoryId!];
    }
    // FTS5 与 LIKE 都保留在主表查询路径上：主表始终是访问控制的事实来源，
    // 这样归档/AI 权限/软删除等过滤条件不会因索引策略不同而失效。
    return _documentDao.query(query, categoryIds: categoryIds);
  }

  Future<int> count(
    KnowledgeQuery query, {
    bool includeDescendants = true,
  }) async {
    List<String>? categoryIds;
    if (query.categoryId != null && query.categoryId!.isNotEmpty) {
      categoryIds = includeDescendants && query.includeDescendants
          ? await _categoryDao.descendantIds(query.categoryId!)
          : <String>[query.categoryId!];
    }
    return _documentDao.count(query, categoryIds: categoryIds);
  }

  /// AI 检索：只返回 `ai_access_enabled = 1` 且未归档、未删除的文档。
  Future<List<KnowledgeDocument>> aiSearch({
    String keyword = '',
    String? categoryId,
    int limit = 8,
  }) async {
    List<String>? categoryIds;
    if (categoryId != null && categoryId.isNotEmpty) {
      categoryIds = await _categoryDao.descendantIds(categoryId);
    }
    return _documentDao.aiSearchable(
      keyword: keyword,
      limit: limit.clamp(1, 20),
      categoryIds: categoryIds,
    );
  }

  /// 与资产关联且允许 AI 读取的知识。
  Future<List<KnowledgeDocument>> forAsset(
    String assetId, {
    bool onlyAiReadable = false,
    int limit = 10,
  }) async {
    final ids = await _relationDao.documentIdsOfAsset(assetId);
    return _filter(ids, onlyAiReadable: onlyAiReadable, limit: limit);
  }

  /// 与任务定义关联且允许 AI 读取的知识。
  Future<List<KnowledgeDocument>> forTask(
    String taskId, {
    bool onlyAiReadable = false,
    int limit = 10,
  }) async {
    final ids = await _relationDao.documentIdsOfTask(taskId);
    return _filter(ids, onlyAiReadable: onlyAiReadable, limit: limit);
  }

  /// 与任务执行记录关联且允许 AI 读取的知识。
  Future<List<KnowledgeDocument>> forTaskInstance(
    String instanceId, {
    bool onlyAiReadable = false,
    int limit = 10,
  }) async {
    final ids = await _relationDao.documentIdsOfInstance(instanceId);
    return _filter(ids, onlyAiReadable: onlyAiReadable, limit: limit);
  }

  /// 读取单篇文档（AI 工具专用，强制执行访问过滤）。
  Future<KnowledgeDocument?> aiReadableDocument(String documentId) async {
    final document = await _documentDao.findById(documentId);
    if (document == null) return null;
    if (!document.isAiReadable) return null;
    return document;
  }

  Future<List<KnowledgeDocument>> _filter(
    List<String> ids, {
    required bool onlyAiReadable,
    required int limit,
  }) async {
    if (ids.isEmpty) return const <KnowledgeDocument>[];
    try {
      final documents = await _documentDao.listByIds(ids);
      final filtered = onlyAiReadable
          ? documents.where((item) => item.isAiReadable)
          : documents.where((item) => !item.isArchived && !item.isDeleted);
      return filtered.take(limit).toList(growable: false);
    } on Object catch (error) {
      LoggerUtils.w('按关联读取知识失败：$error');
      return const <KnowledgeDocument>[];
    }
  }
}
