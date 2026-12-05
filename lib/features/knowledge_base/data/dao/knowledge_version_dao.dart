import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';

import '../models/knowledge_version.dart';

/// 知识历史版本访问对象。
class KnowledgeVersionDao {
  KnowledgeVersionDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_document_versions';

  Future<void> insert(KnowledgeVersion version) async {
    await _db.insert(table, version.toMap());
  }

  Future<KnowledgeVersion?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeVersion.fromMap(rows.first);
  }

  Future<List<KnowledgeVersion>> listByDocument(String documentId) async {
    final rows = await _db.query(
      table,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      orderBy: 'version_number DESC',
    );
    return rows.map(KnowledgeVersion.fromMap).toList(growable: false);
  }

  Future<int> latestVersionNumber(String documentId) async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(MAX(version_number), 0) AS n FROM $table '
      'WHERE document_id = ?',
      <Object?>[documentId],
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  Future<int> countByDocument(String documentId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table WHERE document_id = ?',
      <Object?>[documentId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 只保留最近 [keep] 个版本；附件引用清理由附件服务处理。
  Future<int> pruneOldVersions(String documentId, int keep) async {
    if (keep <= 0) return 0;
    return _db.rawDelete(
      '''
      DELETE FROM $table
      WHERE document_id = ?
        AND id NOT IN (
          SELECT id FROM $table WHERE document_id = ?
          ORDER BY version_number DESC LIMIT ?
        )
      ''',
      <Object?>[documentId, documentId, keep],
    );
  }
}

/// 知识编辑草稿访问对象。
class KnowledgeDraftDao {
  KnowledgeDraftDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_drafts';

  /// 保存草稿：已有文档保持一条草稿（数据库部分唯一索引保证）。
  Future<void> save(KnowledgeDraft draft) async {
    final existing = draft.documentId == null
        ? await findById(draft.id)
        : await findByDocument(draft.documentId!);
    if (existing == null) {
      await _db.insert(table, draft.toMap());
      return;
    }
    final merged = KnowledgeDraft(
      id: existing.id,
      documentId: draft.documentId,
      baseRevision: draft.baseRevision,
      categoryId: draft.categoryId,
      title: draft.title,
      summary: draft.summary,
      content: draft.content,
      documentType: draft.documentType,
      metadata: draft.metadata,
      tags: draft.tags,
      attachments: draft.attachments,
      createdAt: existing.createdAt,
      updatedAt: draft.updatedAt,
    );
    await _db.update(
      table,
      merged.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[existing.id],
    );
  }

  Future<KnowledgeDraft?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeDraft.fromMap(rows.first);
  }

  Future<KnowledgeDraft?> findByDocument(String documentId) async {
    final rows = await _db.query(
      table,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeDraft.fromMap(rows.first);
  }

  Future<List<KnowledgeDraft>> listAll({int limit = 50}) async {
    final rows = await _db.query(
      table,
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(KnowledgeDraft.fromMap).toList(growable: false);
  }

  Future<void> delete(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> deleteByDocument(String documentId) async {
    await _db.delete(
      table,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
    );
  }

  Future<int> count() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS c FROM $table');
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 删除空白草稿（标题与正文为空、无标签、无附件）。
  ///
  /// 编辑页打开时会立即创建草稿记录并按间隔自动保存；用户反复进出
  /// 但未输入任何内容时会留下空壳记录。启动时清理，避免无限堆积。
  Future<int> deleteEmpty({DateTime? before}) async {
    final cutoff = DateTimeUtils.toUtcMs(
      before ?? DateTime.now().subtract(const Duration(hours: 1)),
    );
    return _db.rawDelete(
      '''
      DELETE FROM $table
      WHERE trim(title) = ''
        AND trim(content) = ''
        AND (summary IS NULL OR trim(summary) = '')
        AND tags_json = '[]'
        AND attachments_json = '[]'
        AND updated_at < ?
      ''',
      <Object?>[cutoff],
    );
  }

  /// 删除长期未更新的草稿（默认 30 天）。
  ///
  /// 只删除「未保存为正式文档」的编辑内容，正式文档与历史版本不受影响。
  Future<int> deleteUpdatedBefore(DateTime cutoff) async {
    return _db.delete(
      table,
      where: 'updated_at < ?',
      whereArgs: <Object?>[DateTimeUtils.toUtcMs(cutoff)],
    );
  }
}
