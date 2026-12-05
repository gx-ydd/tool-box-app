import 'package:sqflite/sqflite.dart';

import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';

/// 知识关联条目（目标 ID + 关系类型）。
class KnowledgeLinkItem {
  const KnowledgeLinkItem({
    required this.id,
    required this.targetId,
    required this.relationType,
    this.description,
    this.createdAt,
  });

  final String id;
  final String targetId;
  final String relationType;
  final String? description;
  final DateTime? createdAt;
}

/// 知识关联访问对象：资产、任务定义、任务执行记录与文档内部引用。
///
/// 任务定义与单次执行记录分开存储，避免周期任务的故障记录错误关联到所有执行周期。
class KnowledgeRelationDao {
  KnowledgeRelationDao(this._db);

  final DatabaseExecutor _db;

  static const String assetTable = 'knowledge_asset_relations';
  static const String taskTable = 'knowledge_task_relations';
  static const String instanceTable = 'knowledge_task_instance_relations';
  static const String linkTable = 'knowledge_document_links';

  // ------------------------------------------------------------ 资产

  Future<void> upsertAsset({
    required String documentId,
    required String assetId,
    String relationType = 'reference',
    String? description,
  }) async {
    final now = DateTime.now();
    final existing = await _db.query(
      assetTable,
      where: 'document_id = ? AND asset_id = ?',
      whereArgs: <Object?>[documentId, assetId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await _db.update(
        assetTable,
        <String, Object?>{
          'relation_type': relationType,
          'description': description,
          'updated_at': DateTimeUtils.toUtcMs(now),
        },
        where: 'document_id = ? AND asset_id = ?',
        whereArgs: <Object?>[documentId, assetId],
      );
      return;
    }
    await _db.insert(assetTable, <String, Object?>{
      'id': IdUtils.next(),
      'document_id': documentId,
      'asset_id': assetId,
      'relation_type': relationType,
      'description': description,
      'created_at': DateTimeUtils.toUtcMs(now),
      'updated_at': DateTimeUtils.toUtcMs(now),
    });
  }

  Future<List<KnowledgeLinkItem>> assetsOfDocument(String documentId) async {
    final rows = await _db.query(
      assetTable,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      orderBy: 'created_at ASC',
    );
    return rows
        .map(
          (row) => KnowledgeLinkItem(
            id: row['id'] as String,
            targetId: row['asset_id'] as String,
            relationType: (row['relation_type'] as String?) ?? 'reference',
            description: row['description'] as String?,
            createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> documentIdsOfAsset(String assetId) async {
    final rows = await _db.query(
      assetTable,
      columns: <String>['document_id'],
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
    );
    return rows
        .map((row) => row['document_id'] as String)
        .toList(growable: false);
  }

  Future<void> deleteAsset({
    required String documentId,
    required String assetId,
  }) async {
    await _db.delete(
      assetTable,
      where: 'document_id = ? AND asset_id = ?',
      whereArgs: <Object?>[documentId, assetId],
    );
  }

  // ------------------------------------------------------------ 任务定义

  Future<void> upsertTask({
    required String documentId,
    required String taskId,
    String relationType = 'reference',
    String? description,
  }) async {
    await _db.insert(taskTable, <String, Object?>{
      'id': IdUtils.next(),
      'document_id': documentId,
      'task_id': taskId,
      'relation_type': relationType,
      'description': description,
      'created_at': DateTimeUtils.toUtcMs(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<KnowledgeLinkItem>> tasksOfDocument(String documentId) async {
    final rows = await _db.query(
      taskTable,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      orderBy: 'created_at ASC',
    );
    return rows
        .map(
          (row) => KnowledgeLinkItem(
            id: row['id'] as String,
            targetId: row['task_id'] as String,
            relationType: (row['relation_type'] as String?) ?? 'reference',
            description: row['description'] as String?,
            createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> documentIdsOfTask(String taskId) async {
    final rows = await _db.query(
      taskTable,
      columns: <String>['document_id'],
      where: 'task_id = ?',
      whereArgs: <Object?>[taskId],
    );
    return rows
        .map((row) => row['document_id'] as String)
        .toList(growable: false);
  }

  Future<void> deleteTask({
    required String documentId,
    required String taskId,
  }) async {
    await _db.delete(
      taskTable,
      where: 'document_id = ? AND task_id = ?',
      whereArgs: <Object?>[documentId, taskId],
    );
  }

  // ------------------------------------------------------------ 执行记录

  Future<void> upsertInstance({
    required String documentId,
    required String instanceId,
    String relationType = 'reference',
    String? description,
  }) async {
    await _db.insert(instanceTable, <String, Object?>{
      'id': IdUtils.next(),
      'document_id': documentId,
      'task_instance_id': instanceId,
      'relation_type': relationType,
      'description': description,
      'created_at': DateTimeUtils.toUtcMs(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<KnowledgeLinkItem>> instancesOfDocument(String documentId) async {
    final rows = await _db.query(
      instanceTable,
      where: 'document_id = ?',
      whereArgs: <Object?>[documentId],
      orderBy: 'created_at ASC',
    );
    return rows
        .map(
          (row) => KnowledgeLinkItem(
            id: row['id'] as String,
            targetId: row['task_instance_id'] as String,
            relationType: (row['relation_type'] as String?) ?? 'reference',
            description: row['description'] as String?,
            createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> documentIdsOfInstance(String instanceId) async {
    final rows = await _db.query(
      instanceTable,
      columns: <String>['document_id'],
      where: 'task_instance_id = ?',
      whereArgs: <Object?>[instanceId],
    );
    return rows
        .map((row) => row['document_id'] as String)
        .toList(growable: false);
  }

  // ------------------------------------------------------------ 文档内部引用

  Future<void> upsertDocumentLink({
    required String sourceDocumentId,
    required String targetDocumentId,
    String relationType = 'related',
  }) async {
    await _db.insert(linkTable, <String, Object?>{
      'id': IdUtils.next(),
      'source_document_id': sourceDocumentId,
      'target_document_id': targetDocumentId,
      'relation_type': relationType,
      'created_at': DateTimeUtils.toUtcMs(DateTime.now()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<KnowledgeLinkItem>> relatedDocuments(
    String documentId, {
    bool bidirectional = true,
  }) async {
    final rows = await _db.rawQuery(
      bidirectional
          ? '''
            SELECT * FROM $linkTable
            WHERE source_document_id = ? OR target_document_id = ?
            ORDER BY created_at ASC
          '''
          : 'SELECT * FROM $linkTable WHERE source_document_id = ? '
                'ORDER BY created_at ASC',
      bidirectional ? <Object?>[documentId, documentId] : <Object?>[documentId],
    );
    return rows
        .map((row) {
          final source = row['source_document_id'] as String;
          final target = row['target_document_id'] as String;
          final other = source == documentId ? target : source;
          return KnowledgeLinkItem(
            id: row['id'] as String,
            targetId: other,
            relationType: (row['relation_type'] as String?) ?? 'related',
            createdAt: DateTimeUtils.fromUtcMs(row['created_at'] as int),
          );
        })
        .toList(growable: false);
  }

  Future<void> deleteDocumentLink({
    required String sourceDocumentId,
    required String targetDocumentId,
  }) async {
    await _db.delete(
      linkTable,
      where:
          '(source_document_id = ? AND target_document_id = ?) '
          'OR (source_document_id = ? AND target_document_id = ?)',
      whereArgs: <Object?>[
        sourceDocumentId,
        targetDocumentId,
        targetDocumentId,
        sourceDocumentId,
      ],
    );
  }
}
