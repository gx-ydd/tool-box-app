import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../data/dao/knowledge_category_dao.dart';
import '../../data/dao/knowledge_category_favorite_dao.dart';
import '../../data/dao/knowledge_document_dao.dart';
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_category_shortcut.dart';

/// 知识库首页「常用分类」业务服务。
///
/// 关键约束：
/// - 快捷入口唯一事实来源是 `knowledge_category_favorites`，只保存分类 ID 与排序；
/// - 分类名称、图标、父级路径与文档数量全部实时关联，改名/移动后无需回写；
/// - 分类删除由外键级联清理，分类停用时不出现在首页，但不动分类自身状态；
/// - 整个首页查询固定 3 条 SQL（入口、分类、文档计数聚合），不产生 N+1；
/// - 默认常用分类只初始化一次，用户清空后不会再次写入。
class KnowledgeShortcutService {
  KnowledgeShortcutService({
    required KnowledgeCategoryFavoriteDao favoriteDao,
    required KnowledgeCategoryDao categoryDao,
    required KnowledgeDocumentDao documentDao,
    required AppSettingsService settings,
  }) : _favoriteDao = favoriteDao,
       _categoryDao = categoryDao,
       _documentDao = documentDao,
       _settings = settings;

  final KnowledgeCategoryFavoriteDao _favoriteDao;
  final KnowledgeCategoryDao _categoryDao;
  final KnowledgeDocumentDao _documentDao;
  final AppSettingsService _settings;

  /// 首次配置知识库首页时的默认常用分类（使用内置分类的稳定 ID）。
  ///
  /// 只有当前数据库中真实存在且启用的分类才会被写入。
  static const List<String> defaultCategoryIds = <String>[
    'linux',
    'docker',
    'database',
    'web',
  ];

  /// 首页常用分类（按用户排序，已过滤停用与已删除分类）。
  Future<List<KnowledgeCategoryShortcut>> shortcuts() async {
    final ids = await _favoriteDao.ids();
    if (ids.isEmpty) return const <KnowledgeCategoryShortcut>[];
    return _buildShortcuts(ids);
  }

  /// 全部常用分类 ID（包含已停用分类），供「更多分类」页标记已添加状态。
  Future<Set<String>> favoriteIds() async => (await _favoriteDao.ids()).toSet();

  /// 添加到首页。
  Future<bool> add(String categoryId) async {
    final category = await _categoryDao.findById(categoryId);
    if (category == null) {
      throw const AppException(AppErrorType.validation, '知识分类不存在');
    }
    if (!category.isEnabled && !category.isOther) {
      throw const AppException(AppErrorType.validation, '该知识分类已停用');
    }
    return _favoriteDao.add(categoryId);
  }

  /// 从首页移除；只删除快捷关系，分类、子分类与文档全部保留。
  Future<bool> remove(String categoryId) => _favoriteDao.remove(categoryId);

  Future<void> reorder(List<String> categoryIds) =>
      _favoriteDao.reorder(categoryIds);

  /// 恢复默认常用分类。
  Future<void> resetToDefaults() async {
    await _favoriteDao.setAll(await _resolvedDefaults());
    await _settings.setKnowledgeShortcutsInitialized(true);
  }

  /// 一次性初始化默认常用分类。
  ///
  /// 返回 `true` 表示本次真正写入了默认入口。
  Future<bool> ensureInitialized() async {
    if (_settings.knowledgeShortcutsInitialized) return false;

    // 兜底清理历史残留（正常由外键级联完成）。
    await _favoriteDao.pruneOrphans();

    final existing = await _favoriteDao.ids();
    if (existing.isNotEmpty) {
      await _settings.setKnowledgeShortcutsInitialized(true);
      return false;
    }

    final defaults = await _resolvedDefaults();
    if (defaults.isEmpty) {
      // 数据库还没有可用分类：不写标记，等用户创建分类后再初始化。
      return false;
    }
    await _favoriteDao.setAll(defaults);
    await _settings.setKnowledgeShortcutsInitialized(true);
    return true;
  }

  /// 校验并过滤默认分类，只保留真实存在且启用的分类。
  Future<List<String>> _resolvedDefaults() async {
    final categories = await _categoryDao.listAll();
    final byId = <String, KnowledgeCategory>{
      for (final category in categories) category.id: category,
    };
    final result = <String>[];
    for (final id in defaultCategoryIds) {
      final category = byId[id];
      if (category == null || !category.isEnabled) continue;
      result.add(id);
    }
    return result;
  }

  Future<List<KnowledgeCategoryShortcut>> _buildShortcuts(
    List<String> orderedIds,
  ) async {
    // 固定 3 条查询：入口顺序、分类全表、文档计数聚合。
    final categories = await _categoryDao.listAll();
    final counts = await _documentDao.countsByCategory();

    final byId = <String, KnowledgeCategory>{
      for (final category in categories) category.id: category,
    };
    final childrenByParent = <String?, List<String>>{};
    for (final category in categories) {
      childrenByParent
          .putIfAbsent(category.parentId, () => <String>[])
          .add(category.id);
    }

    // 子树文档总量：一次先序遍历缓存，避免逐个分类递归查询数据库。
    final totals = <String, int>{};
    int totalOf(String id) {
      final cached = totals[id];
      if (cached != null) return cached;
      var sum = counts[id] ?? 0;
      for (final childId in childrenByParent[id] ?? const <String>[]) {
        sum += totalOf(childId);
      }
      totals[id] = sum;
      return sum;
    }

    final result = <KnowledgeCategoryShortcut>[];
    for (var i = 0; i < orderedIds.length; i++) {
      final category = byId[orderedIds[i]];
      if (category == null) continue;
      // 分类停用时不在首页正常展示（保留快捷关系，重新启用后自动恢复）。
      if (!category.isEnabled) continue;
      result.add(
        KnowledgeCategoryShortcut(
          category: category,
          sortOrder: i,
          parentPath: _pathOf(category, byId),
          documentCount: counts[category.id] ?? 0,
          totalDocumentCount: totalOf(category.id),
          childCount:
              (childrenByParent[category.id] ?? const <String>[]).length,
        ),
      );
    }
    return result;
  }

  /// 父分类名称链（根 → 直接父级），最多回溯 8 层避免脏数据死循环。
  List<String> _pathOf(
    KnowledgeCategory category,
    Map<String, KnowledgeCategory> byId,
  ) {
    final names = <String>[];
    var currentId = category.parentId;
    var guard = 0;
    while (currentId != null && guard < 8) {
      final parent = byId[currentId];
      if (parent == null) break;
      names.insert(0, parent.name);
      currentId = parent.parentId;
      guard++;
    }
    return names;
  }
}
