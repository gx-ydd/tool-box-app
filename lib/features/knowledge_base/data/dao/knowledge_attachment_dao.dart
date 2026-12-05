import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../models/knowledge_attachment.dart';

/// 知识附件文件访问对象（文件本体在沙盒目录）。
class KnowledgeFileDao {
  KnowledgeFileDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_files';

  Future<void> insert(KnowledgeFile file) async {
    await _db.insert(table, file.toMap());
  }

  Future<KnowledgeFile?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeFile.fromMap(rows.first);
  }

  /// 按内容哈希去重，避免同一文件重复占用空间。
  Future<KnowledgeFile?> findByHash(String sha256, int sizeBytes) async {
    final rows = await _db.query(
      table,
      where: 'sha256 = ? AND file_size_bytes = ?',
      whereArgs: <Object?>[sha256, sizeBytes],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return KnowledgeFile.fromMap(rows.first);
  }

  Future<void> updateStatus(String id, KnowledgeFileStatus status) async {
    await _db.update(
      table,
      <String, Object?>{
        'storage_status': status.wire,
        'updated_at': DateTimeUtils.toUtcMs(DateTime.now()),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> delete(String id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 文件是否仍被当前文档、历史版本或草稿引用（决定能否清理实体文件）。
  Future<bool> isReferenced(String fileId) async {
    final rows = await _db.rawQuery(
      '''
      SELECT
        (SELECT COUNT(*) FROM knowledge_document_attachments WHERE file_id = ?)
        + (SELECT COUNT(*) FROM knowledge_version_attachments WHERE file_id = ?)
        + (SELECT COUNT(*) FROM knowledge_drafts
           WHERE attachments_json LIKE ?) AS c
    ''',
      <Object?>[fileId, fileId, '%"$fileId"%'],
    );
    return ((rows.first['c'] as int?) ?? 0) > 0;
  }

  /// 全部已登记的文件（含可用的与异常的），用于孤立文件巡检。
  Future<List<KnowledgeFile>> listAll({int limit = 5000}) async {
    final rows = await _db.query(
      table,
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(KnowledgeFile.fromMap).toList(growable: false);
  }

  Future<List<KnowledgeFile>> listUnavailable() async {
    final rows = await _db.query(table, where: "storage_status <> 'available'");
    return rows.map(KnowledgeFile.fromMap).toList(growable: false);
  }
}

/// 文档附件关联访问对象。
class KnowledgeAttachmentDao {
  KnowledgeAttachmentDao(this._db);

  final DatabaseExecutor _db;

  static const String table = 'knowledge_document_attachments';
  static const String versionTable = 'knowledge_version_attachments';

  Future<List<KnowledgeAttachment>> listByDocument(String documentId) async {
    final rows = await _db.rawQuery(
      '''
      SELECT a.*, f.id AS file_row_id, f.storage_path, f.original_name,
             f.mime_type, f.extension, f.file_size_bytes, f.sha256,
             f.is_sensitive, f.storage_status, f.created_at AS file_created_at,
             f.updated_at AS file_updated_at
      FROM $table a
      JOIN knowledge_files f ON f.id = a.file_id
      WHERE a.document_id = ?
      ORDER BY a.sort_order ASC, a.created_at ASC
    ''',
      <Object?>[documentId],
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<void> insert({
    required String id,
    required String documentId,
    required String fileId,
    String? displayName,
    int sortOrder = 0,
  }) async {
    await _db.insert(table, <String, Object?>{
      'id': id,
      'document_id': documentId,
      'file_id': fileId,
      'display_name': displayName,
      'sort_order': sortOrder,
      'created_at': DateTimeUtils.toUtcMs(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> deleteByDocument(String documentId) async {
    await _db.delete(
      table,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
    );
  }

  Future<void> delete({
    required String documentId,
    required String fileId,
  }) async {
    await _db.delete(
      table,
      where: 'document_id = ? AND file_id = ?',
      whereArgs: <Object?>[documentId, fileId],
    );
  }

  /// 版本快照附件：历史版本引用的文件不允许被清理。
  Future<void> snapshotForVersion({
    required String versionId,
    required List<String> fileIds,
  }) async {
    if (fileIds.isEmpty) return;
    final batch = _db.batch();
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    for (var i = 0; i < fileIds.length; i++) {
      batch.insert(versionTable, <String, Object?>{
        'version_id': versionId,
        'file_id': fileIds[i],
        'sort_order': i,
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  Future<List<String>> fileIdsOfVersion(String versionId) async {
    final rows = await _db.query(
      versionTable,
      columns: <String>['file_id'],
      where: 'version_id = ?',
      whereArgs: <Object?>[versionId],
      orderBy: 'sort_order ASC',
    );
    return rows.map((row) => row['file_id'] as String).toList(growable: false);
  }

  KnowledgeAttachment _fromRow(Map<String, Object?> row) {
    final file = KnowledgeFile(
      id: (row['file_row_id'] as String?) ?? (row['file_id'] as String),
      storagePath: (row['storage_path'] as String?) ?? '',
      originalName: (row['original_name'] as String?) ?? '',
      mimeType: row['mime_type'] as String?,
      extension: row['extension'] as String?,
      fileSizeBytes: (row['file_size_bytes'] as int?) ?? 0,
      sha256: (row['sha256'] as String?) ?? '',
      isSensitive: (row['is_sensitive'] as int? ?? 0) == 1,
      storageStatus: KnowledgeFileStatus.fromWire(
        row['storage_status'] as String?,
      ),
      createdAt: DateTimeUtils.fromUtcMs(row['file_created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(row['file_updated_at'] as int),
    );
    return KnowledgeAttachment(
      id: row['id'] as String,
      documentId: row['document_id'] as String,
      fileId: row['file_id'] as String,
      displayName: row['display_name'] as String?,
      sortOrder: (row['sort_order'] as int?) ?? 0,
      createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
      file: file,
    );
  }
}
