import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/knowledge_category.dart';

/// 知识分类访问对象。
///
/// 采用邻接表：`parent_id` 为空表示根分类；
/// 同级重名由数据库部分唯一索引 + 业务层校验双重保证。
class KnowledgeCategoryDao {
  KnowledgeCategoryDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_categories';

  Future<List<KnowledgeCategory>> listAll({bool onlyEnabled = false}) async {
    final rows = await _db.query(
      table,
      where: onlyEnabled ? 'is_enabled = 1' : null,
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(KnowledgeCategory.fromMap).toList(growable: false);
  }

  Future<KnowledgeCategory?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeCategory.fromMap(rows.first);
  }

  Future<KnowledgeCategory?> findOther() async =>
      findById(KnowledgeCategory.otherId);

  /// 同级同名查询（根分类用 `parent_id IS NULL`）。
  Future<KnowledgeCategory?> findSiblingByName({
    required String? parentId,
    required String normalizedName,
  }) async {
    final rows = await _db.query(
      table,
      where: parentId == null
          ? 'parent_id IS NULL AND normalized_name = ?'
          : 'parent_id = ? AND normalized_name = ?',
      whereArgs: parentId == null
          ? <Object?>[normalizedName]
          : <Object?>[parentId, normalizedName],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeCategory.fromMap(rows.first);
  }

  Future<void> insert(KnowledgeCategory category) async {
    await _db.insert(table, category.toMap());
  }

  Future<void> update(KnowledgeCategory category) async {
    await _db.update(
      table,
      category.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[category.id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<int> nextSortOrder(String? parentId) async {
    final rows = await _db.rawQuery(
      parentId == null
          ? 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $table '
                'WHERE parent_id IS NULL'
          : 'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $table '
                'WHERE parent_id = ?',
      parentId == null ? null : <Object?>[parentId],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<void> reorder({
    required String? parentId,
    required List<String> orderedIds,
  }) async {
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    final batch = _db.batch();
    for (var i = 0; i < orderedIds.length; i++) {
      batch.update(
        table,
        <String, Object?>{'sort_order': i, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[orderedIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 删除分类时把子分类挂到新的父分类下。
  Future<void> reparentChildren({
    required String fromParentId,
    required String? toParentId,
  }) async {
    await _db.rawUpdate(
      'UPDATE $table SET parent_id = ?, updated_at = ? WHERE parent_id = ?',
      <Object?>[
        toParentId,
        DateTimeUtils.toUtcMs(DateTime.now()),
        fromParentId,
      ],
    );
  }

  /// 分类下的直属文档数量（文档数与统计值均来自聚合查询）。
  Future<Map<String, int>> documentCounts() async {
    final rows = await _db.rawQuery('''
      SELECT category_id, COUNT(*) AS c FROM knowledge_documents
      WHERE deleted_at IS NULL
      GROUP BY category_id
    ''');
    return <String, int>{
      for (final row in rows)
        (row['category_id'] as String?) ?? '': (row['c'] as int?) ?? 0,
    };
  }

  Future<int> countDocuments(String categoryId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM knowledge_documents '
      'WHERE category_id = ? AND deleted_at IS NULL',
      <Object?>[categoryId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 是否仍有子分类（删除前检查）。
  Future<int> countChildren(String categoryId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table WHERE parent_id = ?',
      <Object?>[categoryId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 分类树下全部后代 ID（含自身），用于“包含子分类”的查询与移动校验。
  Future<List<String>> descendantIds(String rootId) async {
    final rows = await _db.rawQuery(
      '''
      WITH RECURSIVE tree(id) AS (
        SELECT id FROM $table WHERE id = ?
        UNION ALL
        SELECT c.id FROM $table c JOIN tree t ON c.parent_id = t.id
      )
      SELECT id FROM tree
    ''',
      <Object?>[rootId],
    );
    return rows.map((row) => row['id'] as String).toList(growable: false);
  }

  /// 计算指定分类的层级深度（根为 1）。
  Future<int> depthOf(String categoryId) async {
    var depth = 1;
    var current = categoryId;
    // 最多回溯 8 层，避免异常数据导致死循环。
    for (var i = 0; i < 8; i++) {
      final rows = await _db.query(
        table,
        columns: <String>['parent_id'],
        where: 'id = ?',
        whereArgs: <Object?>[current],
        limit: 1,
      );
      if (rows.isEmpty) break;
      final parentId = rows.first['parent_id'] as String?;
      if (parentId == null) break;
      depth++;
      current = parentId;
    }
    return depth;
  }

  /// 子树最大深度（用于移动后深度校验）。
  Future<int> subtreeHeight(String categoryId) async {
    final rows = await _db.rawQuery(
      '''
      WITH RECURSIVE tree(id, depth) AS (
        SELECT id, 1 FROM $table WHERE id = ?
        UNION ALL
        SELECT c.id, t.depth + 1 FROM $table c JOIN tree t ON c.parent_id = t.id
      )
      SELECT COALESCE(MAX(depth), 1) AS d FROM tree
    ''',
      <Object?>[categoryId],
    );
    return (rows.first['d'] as int?) ?? 1;
  }
}
