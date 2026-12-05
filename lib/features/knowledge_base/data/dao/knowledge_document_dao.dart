import 'package:sqflite/sqflite.dart';

import '../../../../core/database/schema_v5.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../models/knowledge_document.dart';
import '../models/knowledge_query.dart';

/// 知识文档访问对象。
///
/// 约定：
/// - 主表是唯一事实来源，FTS5 只是可重建的索引；
/// - 所有文本查询均使用参数绑定；
/// - 列表查询默认过滤软删除与归档文档；
/// - 阅读计数不修改 `updated_at`，避免影响「最近编辑」排序。
class KnowledgeDocumentDao {
  KnowledgeDocumentDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_documents';

  Future<void> insert(KnowledgeDocument document) async {
    await _db.insert(table, document.toMap());
    await _syncFts(document);
  }

  Future<void> update(KnowledgeDocument document) async {
    await _db.update(
      table,
      document.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[document.id],
    );
    await _syncFts(document);
  }

  Future<KnowledgeDocument?> findById(
    String id, {
    bool includeDeleted = false,
  }) async {
    final rows = await _db.query(
      table,
      where: includeDeleted ? 'id = ?' : 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeDocument.fromMap(rows.first);
  }

  /// 软删除：保留历史与版本，仅从列表与统计中移除。
  Future<void> softDelete(String id, DateTime deletedAt) async {
    await _db.update(
      table,
      <String, Object?>{'deleted_at': DateTimeUtils.toUtcMs(deletedAt)},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    await _removeFts(id);
  }

  Future<void> restore(String id) async {
    await _db.update(
      table,
      <String, Object?>{'deleted_at': null},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    final document = await findById(id, includeDeleted: true);
    if (document != null) await _syncFts(document);
  }

  /// 分类被删除时批量迁移文档（不改变文档更新时间排序语义）。
  Future<void> reassignCategory(
    String fromCategoryId,
    String toCategoryId,
  ) async {
    await _db.rawUpdate(
      'UPDATE $table SET category_id = ? WHERE category_id = ?',
      <Object?>[toCategoryId, fromCategoryId],
    );
  }

  /// 记录一次阅读：只更新阅读计数与最后阅读时间。
  Future<void> recordView(String id, DateTime at) async {
    await _db.rawUpdate(
      'UPDATE $table SET view_count = view_count + 1, last_viewed_at = ? '
      'WHERE id = ?',
      <Object?>[DateTimeUtils.toUtcMs(at), id],
    );
  }

  Future<void> updateFlags(
    String id, {
    bool? isFavorite,
    bool? isPinned,
    bool? aiAccessEnabled,
    bool? isArchived,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTimeUtils.toUtcMs(DateTime.now()),
    };
    if (isFavorite != null) values['is_favorite'] = isFavorite ? 1 : 0;
    if (isPinned != null) values['is_pinned'] = isPinned ? 1 : 0;
    if (aiAccessEnabled != null) {
      values['ai_access_enabled'] = aiAccessEnabled ? 1 : 0;
    }
    if (isArchived != null) values['is_archived'] = isArchived ? 1 : 0;
    await _db.update(table, values, where: 'id = ?', whereArgs: <Object?>[id]);
    final document = await findById(id, includeDeleted: true);
    if (document != null && document.isArchived) {
      await _removeFts(id);
    } else if (document != null) {
      await _syncFts(document);
    }
  }

  /// 分页查询；[categoryIds] 为分类过滤（已展开子分类）。
  Future<List<KnowledgeDocument>> query(
    KnowledgeQuery query, {
    List<String>? categoryIds,
  }) async {
    final filter = _buildWhere(query, categoryIds: categoryIds);
    final rows = await _db.rawQuery(
      'SELECT d.* FROM $table d ${filter.join} WHERE ${filter.where} '
      'ORDER BY ${_orderBy(query)} LIMIT ? OFFSET ?',
      <Object?>[...filter.args, query.pageSize, query.offset],
    );
    return rows.map(KnowledgeDocument.fromMap).toList(growable: false);
  }

  /// 与 [query] 匹配的总数（用于分页）。
  Future<int> count(KnowledgeQuery query, {List<String>? categoryIds}) async {
    final filter = _buildWhere(query, categoryIds: categoryIds);
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table d ${filter.join} '
      'WHERE ${filter.where}',
      filter.args,
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<KnowledgeStats> stats() async {
    final rows = await _db.rawQuery('''
      SELECT
        SUM(CASE WHEN deleted_at IS NULL THEN 1 ELSE 0 END) AS total,
        SUM(CASE WHEN deleted_at IS NULL AND is_favorite = 1 THEN 1 ELSE 0 END)
          AS favorites,
        SUM(CASE WHEN deleted_at IS NULL AND category_id = 'other' THEN 1 ELSE 0 END)
          AS uncategorized
      FROM $table
    ''');
    final row = rows.first;
    final categoryRows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM knowledge_categories',
    );
    return KnowledgeStats(
      totalDocuments: (row['total'] as int?) ?? 0,
      favoriteDocuments: (row['favorites'] as int?) ?? 0,
      uncategorizedDocuments: (row['uncategorized'] as int?) ?? 0,
      totalCategories: (categoryRows.first['c'] as int?) ?? 0,
    );
  }

  /// 按分类统计文档数量（含子孙分类由业务层汇总）。
  Future<Map<String, int>> countsByCategory() async {
    final rows = await _db.rawQuery(
      'SELECT category_id, COUNT(*) AS c FROM $table '
      'WHERE deleted_at IS NULL GROUP BY category_id',
    );
    return <String, int>{
      for (final row in rows)
        (row['category_id'] as String?) ?? '': (row['c'] as int?) ?? 0,
    };
  }

  Future<Map<String, int>> countsByType() async {
    final rows = await _db.rawQuery(
      'SELECT document_type, COUNT(*) AS c FROM $table '
      'WHERE deleted_at IS NULL GROUP BY document_type',
    );
    return <String, int>{
      for (final row in rows)
        (row['document_type'] as String?) ?? '': (row['c'] as int?) ?? 0,
    };
  }

  /// 关联查询：某资产/任务关联的文档 ID。
  Future<List<KnowledgeDocument>> listByIds(List<String> ids) async {
    if (ids.isEmpty) return const <KnowledgeDocument>[];
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    final rows = await _db.rawQuery(
      'SELECT * FROM $table WHERE id IN ($placeholders) AND deleted_at IS NULL',
      ids,
    );
    return rows.map(KnowledgeDocument.fromMap).toList(growable: false);
  }

  /// AI 检索：仅返回允许 AI 读取、未归档、未删除的文档。
  Future<List<KnowledgeDocument>> aiSearchable({
    String keyword = '',
    int limit = 10,
    List<String>? categoryIds,
  }) async {
    final args = <Object?>[];
    final where = <String>[
      'd.deleted_at IS NULL',
      'd.is_archived = 0',
      'd.ai_access_enabled = 1',
    ];
    if (keyword.trim().isNotEmpty) {
      final like = '%${_escapeLike(keyword.trim())}%';
      where.add(
        "(d.title LIKE ? ESCAPE '\\' OR d.summary LIKE ? ESCAPE '\\' "
        "OR d.content LIKE ? ESCAPE '\\')",
      );
      args.addAll(<Object?>[like, like, like]);
    }
    if (categoryIds != null && categoryIds.isNotEmpty) {
      where.add(
        'd.category_id IN (${List<String>.filled(categoryIds.length, '?').join(',')})',
      );
      args.addAll(categoryIds);
    }
    final rows = await _db.rawQuery(
      'SELECT d.* FROM $table d WHERE ${where.join(' AND ')} '
      'ORDER BY d.is_pinned DESC, d.updated_at DESC LIMIT ?',
      <Object?>[...args, limit],
    );
    return rows.map(KnowledgeDocument.fromMap).toList(growable: false);
  }

  // ------------------------------------------------------------ 内部方法

  ({String join, String where, List<Object?> args}) _buildWhere(
    KnowledgeQuery query, {
    List<String>? categoryIds,
  }) {
    final conditions = <String>['d.deleted_at IS NULL', 'd.is_archived = 0'];
    final args = <Object?>[];
    // JOIN 子句中的占位符先于 WHERE 出现，必须单独收集后前置。
    final joinArgs = <Object?>[];
    var join = '';

    if (query.onlyAiReadable) {
      conditions.add('d.ai_access_enabled = 1');
    }
    if (categoryIds != null) {
      if (categoryIds.isEmpty) {
        conditions.add('1 = 0');
      } else {
        final placeholders = List<String>.filled(
          categoryIds.length,
          '?',
        ).join(',');
        conditions.add('d.category_id IN ($placeholders)');
        args.addAll(categoryIds);
      }
    }
    if (query.documentType != null) {
      conditions.add('d.document_type = ?');
      args.add(query.documentType!.wire);
    }
    if (query.tagId != null) {
      join =
          'JOIN knowledge_document_tags dt ON dt.document_id = d.id '
          'AND dt.tag_id = ?';
      joinArgs.add(query.tagId);
    }
    switch (query.scope) {
      case KnowledgeScope.favorites:
        conditions.add('d.is_favorite = 1');
      case KnowledgeScope.pinned:
        conditions.add('d.is_pinned = 1');
      case KnowledgeScope.recentViewed:
        conditions.add('d.last_viewed_at IS NOT NULL');
      case KnowledgeScope.uncategorized:
        conditions.add("d.category_id = 'other'");
      case KnowledgeScope.all:
      case KnowledgeScope.recentEdited:
        break;
    }

    if (query.hasKeyword) {
      final like = '%${_escapeLike(query.keyword.trim())}%';
      conditions.add(
        "(d.title LIKE ? ESCAPE '\\' OR d.summary LIKE ? ESCAPE '\\' "
        "OR d.content LIKE ? ESCAPE '\\' OR EXISTS ("
        'SELECT 1 FROM knowledge_document_tags dt2 '
        'JOIN knowledge_tags t ON t.id = dt2.tag_id '
        "WHERE dt2.document_id = d.id AND t.name LIKE ? ESCAPE '\\'))",
      );
      args.addAll(<Object?>[like, like, like, like]);
    }

    return (
      join: join,
      where: conditions.join(' AND '),
      args: <Object?>[...joinArgs, ...args],
    );
  }

  String _orderBy(KnowledgeQuery query) {
    switch (query.sort) {
      case KnowledgeListSort.updatedDesc:
        return 'd.is_pinned DESC, d.updated_at DESC';
      case KnowledgeListSort.createdDesc:
        return 'd.is_pinned DESC, d.created_at DESC';
      case KnowledgeListSort.viewedDesc:
        return 'd.is_pinned DESC, COALESCE(d.last_viewed_at, 0) DESC, '
            'd.updated_at DESC';
      case KnowledgeListSort.titleAsc:
        return 'd.is_pinned DESC, d.title ASC';
    }
  }

  /// 同步全文索引；FTS 不可用或文档不可检索时移除索引。
  Future<void> _syncFts(KnowledgeDocument document) async {
    if (!KnowledgeFts.supported) return;
    try {
      await _db.delete(
        KnowledgeFts.table,
        where: 'document_id = ?',
        whereArgs: <Object?>[document.id],
      );
      if (document.isArchived || document.isDeleted) return;
      final tagRows = await _db.rawQuery(
        '''
        SELECT t.name FROM knowledge_document_tags dt
        JOIN knowledge_tags t ON t.id = dt.tag_id
        WHERE dt.document_id = ?
      ''',
        <Object?>[document.id],
      );
      final tagsText = tagRows
          .map((row) => (row['name'] as String?) ?? '')
          .where((name) => name.isNotEmpty)
          .join(' ');
      await _db.insert(KnowledgeFts.table, <String, Object?>{
        'document_id': document.id,
        'title': document.title,
        'summary': document.summary,
        'content': document.content,
        'tags_text': tagsText,
      });
    } on Object catch (error) {
      // 索引失败不影响主表写入，检索会降级为 LIKE。
      LoggerUtils.w('同步知识全文索引失败：$error');
    }
  }

  Future<void> _removeFts(String id) async {
    if (!KnowledgeFts.supported) return;
    try {
      await _db.delete(
        KnowledgeFts.table,
        where: 'document_id = ?',
        whereArgs: <Object?>[id],
      );
    } on Object catch (error) {
      LoggerUtils.w('清理知识全文索引失败：$error');
    }
  }

  static String _escapeLike(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
