import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/knowledge_category_dao.dart';
import '../../data/dao/knowledge_document_dao.dart';
import '../../data/models/knowledge_category.dart';

/// 分类删除影响评估。
class KnowledgeDeleteImpact {
  const KnowledgeDeleteImpact({
    required this.documentCount,
    required this.childCount,
    required this.canDelete,
    this.blockReason,
  });

  final int documentCount;
  final int childCount;
  final bool canDelete;
  final String? blockReason;

  bool get needsMigration => documentCount > 0 || childCount > 0;
}

/// 分类删除结果。
class KnowledgeDeleteResult {
  const KnowledgeDeleteResult({
    required this.migratedDocuments,
    required this.migratedChildren,
  });

  final int migratedDocuments;
  final int migratedChildren;
}

/// 知识分类业务服务。
///
/// 约束：
/// - 分类为邻接表结构，不写死一级/二级字段；
/// - 默认最多 5 级，由业务层校验；
/// - 禁止自引用与循环引用；
/// - 同级分类名称唯一（含根分类）；
/// - 「其他」为固定兜底分类，不可删除。
class KnowledgeCategoryService {
  KnowledgeCategoryService({
    required KnowledgeCategoryDao categoryDao,
    required KnowledgeDocumentDao documentDao,
  }) : _categoryDao = categoryDao,
       _documentDao = documentDao;

  final KnowledgeCategoryDao _categoryDao;
  final KnowledgeDocumentDao _documentDao;

  static const int maxNameLength = 30;

  Future<List<KnowledgeCategory>> flat({bool onlyEnabled = false}) =>
      _categoryDao.listAll(onlyEnabled: onlyEnabled);

  /// 构建分类树并附带聚合的文档数量。
  Future<List<KnowledgeCategoryNode>> tree({bool onlyEnabled = false}) async {
    final categories = await _categoryDao.listAll(onlyEnabled: onlyEnabled);
    final counts = await _documentDao.countsByCategory();
    final byParent = <String?, List<KnowledgeCategory>>{};
    for (final category in categories) {
      byParent
          .putIfAbsent(category.parentId, () => <KnowledgeCategory>[])
          .add(category);
    }
    for (final list in byParent.values) {
      list.sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
      });
    }

    List<KnowledgeCategoryNode> build(String? parentId, int depth) {
      final children = byParent[parentId] ?? const <KnowledgeCategory>[];
      return children
          .map((category) {
            final childNodes = build(category.id, depth + 1);
            final ownCount = counts[category.id] ?? 0;
            final total =
                ownCount +
                childNodes.fold<int>(
                  0,
                  (sum, node) => sum + node.totalDocumentCount,
                );
            return KnowledgeCategoryNode(
              category: category,
              depth: depth,
              children: childNodes,
              documentCount: ownCount,
              totalDocumentCount: total,
            );
          })
          .toList(growable: false);
    }

    return build(null, 1);
  }

  Future<KnowledgeCategory?> findById(String id) => _categoryDao.findById(id);

  Future<KnowledgeCategory> requireEnabled(String id) async {
    final category = await _categoryDao.findById(id);
    if (category == null) {
      throw const AppException(AppErrorType.validation, '知识分类不存在');
    }
    if (!category.isEnabled && !category.isOther) {
      throw const AppException(AppErrorType.validation, '该知识分类已停用');
    }
    return category;
  }

  Future<KnowledgeCategory> create({
    String? parentId,
    required String name,
    String? description,
    String? iconKey,
    String? color,
  }) async {
    final parent = await _resolveParent(parentId);
    final normalized = _validateName(name);
    final sibling = await _categoryDao.findSiblingByName(
      parentId: parent?.id,
      normalizedName: normalized,
    );
    if (sibling != null) {
      throw const AppException(AppErrorType.validation, '同一层级下已存在同名分类');
    }
    if (parent != null) {
      final depth = await _categoryDao.depthOf(parent.id);
      if (depth + 1 > AppConstants.maxKnowledgeCategoryDepth) {
        throw AppException(
          AppErrorType.validation,
          '分类最多支持 ${AppConstants.maxKnowledgeCategoryDepth} 级',
        );
      }
    }
    final now = DateTime.now();
    final category = KnowledgeCategory(
      id: IdUtils.next(),
      parentId: parent?.id,
      name: name.trim(),
      normalizedName: normalized,
      description: _emptyToNull(description),
      iconKey: iconKey,
      color: color,
      sortOrder: await _categoryDao.nextSortOrder(parent?.id),
      isSystem: false,
      isEnabled: true,
      createdAt: now,
      updatedAt: now,
    );
    await _categoryDao.insert(category);
    return category;
  }

  Future<KnowledgeCategory> update({
    required String id,
    required String name,
    String? description,
    String? iconKey,
    String? color,
  }) async {
    final current = await _categoryDao.findById(id);
    if (current == null) {
      throw const AppException(AppErrorType.validation, '知识分类不存在');
    }
    final normalized = _validateName(name);
    if (normalized != current.normalizedName) {
      final sibling = await _categoryDao.findSiblingByName(
        parentId: current.parentId,
        normalizedName: normalized,
      );
      if (sibling != null && sibling.id != current.id) {
        throw const AppException(AppErrorType.validation, '同一层级下已存在同名分类');
      }
    }
    final updated = current.copyWith(
      name: name.trim(),
      normalizedName: normalized,
      description: () => _emptyToNull(description),
      iconKey: () => iconKey,
      color: () => color,
      updatedAt: DateTime.now(),
    );
    await _categoryDao.update(updated);
    return updated;
  }

  /// 移动分类：禁止移动到自身或子树内，并校验深度上限。
  Future<void> move({required String id, required String? newParentId}) async {
    final current = await _categoryDao.findById(id);
    if (current == null) {
      throw const AppException(AppErrorType.validation, '知识分类不存在');
    }
    if (newParentId == id) {
      throw const AppException(AppErrorType.validation, '不能把分类移动到自身下面');
    }
    final descendants = await _categoryDao.descendantIds(id);
    if (newParentId != null && descendants.contains(newParentId)) {
      throw const AppException(
        AppErrorType.validation,
        '不能把分类移动到自己的子分类下，会造成循环引用',
      );
    }
    final parent = await _resolveParent(newParentId);
    final subtreeHeight = await _categoryDao.subtreeHeight(id);
    final parentDepth = parent == null
        ? 0
        : await _categoryDao.depthOf(parent.id);
    if (parentDepth + subtreeHeight > AppConstants.maxKnowledgeCategoryDepth) {
      throw AppException(
        AppErrorType.validation,
        '移动后分类层级将超过 ${AppConstants.maxKnowledgeCategoryDepth} 级',
      );
    }
    final sibling = await _categoryDao.findSiblingByName(
      parentId: parent?.id,
      normalizedName: current.normalizedName,
    );
    if (sibling != null && sibling.id != id) {
      throw const AppException(AppErrorType.validation, '目标层级下已存在同名分类');
    }
    await _categoryDao.update(
      current.copyWith(
        parentId: () => parent?.id,
        sortOrder: await _categoryDao.nextSortOrder(parent?.id),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> reorder({
    required String? parentId,
    required List<String> orderedIds,
  }) => _categoryDao.reorder(parentId: parentId, orderedIds: orderedIds);

  Future<void> setEnabled(String id, bool enabled) async {
    final current = await _categoryDao.findById(id);
    if (current == null) {
      throw const AppException(AppErrorType.validation, '知识分类不存在');
    }
    if (!enabled && current.isOther) {
      throw const AppException(AppErrorType.validation, '「其他」分类必须保留，不能停用');
    }
    await _categoryDao.update(
      current.copyWith(isEnabled: enabled, updatedAt: DateTime.now()),
    );
  }

  Future<KnowledgeDeleteImpact> impactOf(String id) async {
    final category = await _categoryDao.findById(id);
    if (category == null) {
      return const KnowledgeDeleteImpact(
        documentCount: 0,
        childCount: 0,
        canDelete: false,
        blockReason: '分类不存在',
      );
    }
    if (category.isOther) {
      return const KnowledgeDeleteImpact(
        documentCount: 0,
        childCount: 0,
        canDelete: false,
        blockReason: '「其他」为兜底分类，不能删除',
      );
    }
    final documents = await _categoryDao.countDocuments(id);
    final children = await _categoryDao.countChildren(id);
    return KnowledgeDeleteImpact(
      documentCount: documents,
      childCount: children,
      canDelete: true,
    );
  }

  Future<List<String>> descendantIds(String id) =>
      _categoryDao.descendantIds(id);

  /// 删除分类：含文档或子分类时必须指定迁移目标，绝不静默删除知识文档。
  Future<KnowledgeDeleteResult> delete({
    required String id,
    String? migrateToId,
  }) async {
    final impact = await impactOf(id);
    if (!impact.canDelete) {
      throw AppException(
        AppErrorType.validation,
        impact.blockReason ?? '该分类不能删除',
      );
    }
    if (impact.needsMigration) {
      if (migrateToId == null || migrateToId.isEmpty) {
        throw const AppException(
          AppErrorType.validation,
          '该分类下仍有文档或子分类，请先选择迁移目标',
        );
      }
      if (migrateToId == id) {
        throw const AppException(AppErrorType.validation, '不能迁移到被删除的分类');
      }
      final target = await _categoryDao.findById(migrateToId);
      if (target == null) {
        throw const AppException(AppErrorType.validation, '迁移目标分类不存在');
      }
      final descendants = await _categoryDao.descendantIds(id);
      if (descendants.contains(migrateToId)) {
        throw const AppException(AppErrorType.validation, '不能迁移到该分类的子分类');
      }
    }

    final documents = await _categoryDao.countDocuments(id);
    final children = await _categoryDao.countChildren(id);
    if (documents > 0) {
      await _documentDao.reassignCategory(id, migrateToId!);
    }
    if (children > 0) {
      await _categoryDao.reparentChildren(
        fromParentId: id,
        toParentId: migrateToId,
      );
    }
    await _categoryDao.delete(id);
    return KnowledgeDeleteResult(
      migratedDocuments: documents,
      migratedChildren: children,
    );
  }

  Future<KnowledgeCategory?> _resolveParent(String? parentId) async {
    if (parentId == null || parentId.isEmpty) return null;
    final parent = await _categoryDao.findById(parentId);
    if (parent == null) {
      throw const AppException(AppErrorType.validation, '父分类不存在');
    }
    return parent;
  }

  String _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '分类名称不能为空');
    }
    if (trimmed.length > maxNameLength) {
      throw const AppException(
        AppErrorType.validation,
        '分类名称不能超过 $maxNameLength 个字符',
      );
    }
    return KnowledgeCategory.normalize(trimmed);
  }

  String? _emptyToNull(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
