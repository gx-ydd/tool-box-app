import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../models/knowledge_tag.dart';

/// 知识标签访问对象。
class KnowledgeTagDao {
  KnowledgeTagDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_tags';
  static const String linkTable = 'knowledge_document_tags';

  Future<List<KnowledgeTag>> listAll() async {
    final rows = await _db.query(table, orderBy: 'name ASC');
    return rows.map(KnowledgeTag.fromMap).toList(growable: false);
  }

  Future<KnowledgeTag?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeTag.fromMap(rows.first);
  }

  Future<KnowledgeTag?> findByNormalizedName(String normalizedName) async {
    final rows = await _db.query(
      table,
      where: 'normalized_name = ?',
      whereArgs: <Object?>[normalizedName],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeTag.fromMap(rows.first);
  }

  /// 标签云：带文档使用次数，只统计未删除文档。
  Future<List<KnowledgeTagUsage>> listWithUsage() async {
    final rows = await _db.rawQuery('''
      SELECT t.*, COUNT(d.id) AS usage_count
      FROM $table t
      LEFT JOIN $linkTable dt ON dt.tag_id = t.id
      LEFT JOIN knowledge_documents d ON d.id = dt.document_id
        AND d.deleted_at IS NULL
      GROUP BY t.id
      ORDER BY usage_count DESC, t.name ASC
    ''');
    return rows
        .map(
          (row) => KnowledgeTagUsage(
            tag: KnowledgeTag.fromMap(row),
            documentCount: (row['usage_count'] as int?) ?? 0,
          ),
        )
        .toList(growable: false);
  }

  Future<KnowledgeTag> ensure(String name) async {
    final normalized = KnowledgeTag.normalize(name);
    final existing = await findByNormalizedName(normalized);
    if (existing != null) return existing;
    final now = DateTime.now();
    final tag = KnowledgeTag(
      id: IdUtils.next(),
      name: name.trim(),
      normalizedName: normalized,
      createdAt: now,
      updatedAt: now,
    );
    await _db.insert(
      table,
      tag.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    final stored = await findByNormalizedName(normalized);
    return stored ?? tag;
  }

  Future<List<KnowledgeTag>> tagsOfDocument(String documentId) async {
    final rows = await _db.rawQuery(
      '''
      SELECT t.* FROM $table t
      JOIN $linkTable dt ON dt.tag_id = t.id
      WHERE dt.document_id = ?
      ORDER BY t.name ASC
    ''',
      <Object?>[documentId],
    );
    return rows.map(KnowledgeTag.fromMap).toList(growable: false);
  }

  /// 批量替换文档标签（先删后插，在调用方事务内执行）。
  Future<void> setDocumentTags(
    String documentId,
    List<String> tagIds, {
    DateTime? at,
  }) async {
    final now = DateTimeUtils.toUtcMs(at ?? DateTime.now());
    await _db.delete(
      linkTable,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
    );
    if (tagIds.isEmpty) return;
    final batch = _db.batch();
    for (final tagId in tagIds) {
      batch.insert(linkTable, <String, Object?>{
        'document_id': documentId,
        'tag_id': tagId,
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  /// 清理没有任何文档引用的标签。
  Future<int> pruneUnused() async {
    return _db.rawDelete('''
      DELETE FROM $table WHERE id NOT IN (
        SELECT DISTINCT tag_id FROM $linkTable
      )
    ''');
  }
}
