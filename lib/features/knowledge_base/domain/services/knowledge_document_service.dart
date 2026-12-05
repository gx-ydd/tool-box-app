import 'dart:convert';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/knowledge_attachment_dao.dart';
import '../../data/dao/knowledge_category_dao.dart';
import '../../data/dao/knowledge_document_dao.dart';
import '../../data/dao/knowledge_relation_dao.dart';
import '../../data/dao/knowledge_tag_dao.dart';
import '../../data/dao/knowledge_version_dao.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_query.dart';
import '../../data/models/knowledge_tag.dart';
import '../../data/models/knowledge_version.dart';
import 'knowledge_category_service.dart';

/// 知识文档写入入参。
class KnowledgeDocumentInput {
  const KnowledgeDocumentInput({
    required this.title,
    required this.categoryId,
    this.summary,
    this.content = '',
    this.documentType = KnowledgeDocumentType.note,
    this.codeLanguage,
    this.metadata = const <String, dynamic>{},
    this.tagNames = const <String>[],
    this.isFavorite = false,
    this.isPinned = false,
    this.aiAccessEnabled = false,
    this.sourceType = KnowledgeSourceType.manual,
    this.sourceSessionId,
    this.sourceMessageId,
    this.sourceUrl,
    this.assetIds = const <String>[],
    this.taskIds = const <String>[],
    this.taskInstanceIds = const <String>[],
    this.changeSummary,
  });

  final String title;
  final String categoryId;
  final String? summary;
  final String content;
  final KnowledgeDocumentType documentType;
  final String? codeLanguage;
  final Map<String, dynamic> metadata;
  final List<String> tagNames;
  final bool isFavorite;
  final bool isPinned;
  final bool aiAccessEnabled;
  final KnowledgeSourceType sourceType;
  final String? sourceSessionId;
  final String? sourceMessageId;
  final String? sourceUrl;
  final List<String> assetIds;
  final List<String> taskIds;
  final List<String> taskInstanceIds;
  final String? changeSummary;
}

/// 知识文档业务服务。
///
/// 关键约束：
/// - 正式保存时主表与版本表在同一事务内更新，revision 与 version_number 一致；
/// - 自动保存草稿不产生历史版本；
/// - 恢复历史版本会创建新版本，不覆盖、不删除原版本；
/// - 恢复版本不会自动开启 AI 读取权限。
class KnowledgeDocumentService {
  KnowledgeDocumentService({
    required AppDatabase database,
    required KnowledgeDocumentDao documentDao,
    required KnowledgeCategoryService categoryService,
    required KnowledgeCategoryDao categoryDao,
    required KnowledgeTagDao tagDao,
    required KnowledgeVersionDao versionDao,
    required KnowledgeDraftDao draftDao,
    required KnowledgeAttachmentDao attachmentDao,
    required int Function() versionRetention,
  }) : _database = database,
       _documentDao = documentDao,
       _categoryService = categoryService,
       _categoryDao = categoryDao,
       _tagDao = tagDao,
       _versionDao = versionDao,
       _draftDao = draftDao,
       _attachmentDao = attachmentDao,
       _versionRetention = versionRetention;

  final AppDatabase _database;
  final KnowledgeDocumentDao _documentDao;
  final KnowledgeCategoryService _categoryService;
  final KnowledgeCategoryDao _categoryDao;
  final KnowledgeTagDao _tagDao;
  final KnowledgeVersionDao _versionDao;
  final KnowledgeDraftDao _draftDao;
  final KnowledgeAttachmentDao _attachmentDao;
  final int Function() _versionRetention;

  Future<KnowledgeDocument?> findById(String id) => _documentDao.findById(id);

  /// 文档标签（供详情页与 AI 工具复用）。
  Future<List<KnowledgeTag>> tagsOf(String documentId) =>
      _tagDao.tagsOfDocument(documentId);

  Future<List<KnowledgeDocument>> query(
    KnowledgeQuery query, {
    bool includeDescendants = true,
  }) async {
    final categoryIds = await _resolveCategoryIds(
      query.categoryId,
      includeDescendants: includeDescendants && query.includeDescendants,
    );
    return _documentDao.query(query, categoryIds: categoryIds);
  }

  Future<int> count(
    KnowledgeQuery query, {
    bool includeDescendants = true,
  }) async {
    final categoryIds = await _resolveCategoryIds(
      query.categoryId,
      includeDescendants: includeDescendants && query.includeDescendants,
    );
    return _documentDao.count(query, categoryIds: categoryIds);
  }

  Future<KnowledgeStats> stats() => _documentDao.stats();

  /// 新建文档：主表 + 首个版本。
  Future<KnowledgeDocument> create(KnowledgeDocumentInput input) async {
    final category = await _categoryService.requireEnabled(input.categoryId);
    final title = _validateTitle(input.title);
    final content = _validateContent(input.content);
    final now = DateTime.now();
    final document = KnowledgeDocument(
      id: IdUtils.next(),
      categoryId: category.id,
      title: title,
      summary: _normalizeSummary(input.summary, content),
      content: content,
      documentType: input.documentType,
      codeLanguage: _emptyToNull(input.codeLanguage),
      metadata: input.metadata,
      sourceType: input.sourceType,
      sourceSessionId: input.sourceSessionId,
      sourceMessageId: input.sourceMessageId,
      sourceUrl: _emptyToNull(input.sourceUrl),
      revision: 1,
      contentHash: HashUtils.sha256OfText('$title\n$content'),
      isFavorite: input.isFavorite,
      isPinned: input.isPinned,
      aiAccessEnabled: input.aiAccessEnabled,
      createdAt: now,
      updatedAt: now,
    );

    final db = _database.db;
    await db.transaction((txn) async {
      final documentDao = KnowledgeDocumentDao(txn);
      final tagDao = KnowledgeTagDao(txn);
      final versionDao = KnowledgeVersionDao(txn);
      final relationDao = KnowledgeRelationDao(txn);

      await documentDao.insert(document);
      final tagIds = await _resolveTagIds(tagDao, input.tagNames);
      await tagDao.setDocumentTags(document.id, tagIds, at: now);
      // 新建文档尚无附件；版本快照的标签直接使用本次写入的标签名。
      final version = _buildVersion(
        document: document,
        versionId: IdUtils.next(),
        versionNumber: document.revision,
        source: _versionSourceOf(input.sourceType),
        changeSummary: input.changeSummary ?? '首次创建',
        createdAt: now,
        categoryName: category.name,
        tagNames: _normalizedTagNames(input.tagNames),
        fileIds: const <String>[],
      );
      await versionDao.insert(version);
      await _saveRelations(
        relationDao: relationDao,
        documentId: document.id,
        input: input,
      );
      await KnowledgeDraftDao(txn).deleteByDocument(document.id);
    });
    return document;
  }

  /// 更新文档：revision + 1，并生成新的正式版本。
  Future<KnowledgeDocument> update({
    required KnowledgeDocument document,
    required KnowledgeDocumentInput input,
    required int baseRevision,
  }) async {
    if (baseRevision != document.revision) {
      throw const AppException(
        AppErrorType.validation,
        '该文档已被修改，请重新打开后再编辑，避免覆盖他人的改动',
      );
    }
    final category = await _categoryService.requireEnabled(input.categoryId);
    final title = _validateTitle(input.title);
    final content = _validateContent(input.content);
    final now = DateTime.now();
    final updated = document.copyWith(
      categoryId: category.id,
      title: title,
      summary: () => _normalizeSummary(input.summary, content),
      content: content,
      documentType: input.documentType,
      codeLanguage: () => _emptyToNull(input.codeLanguage),
      metadata: input.metadata,
      revision: document.revision + 1,
      contentHash: () => HashUtils.sha256OfText('$title\n$content'),
      isFavorite: input.isFavorite,
      isPinned: input.isPinned,
      aiAccessEnabled: input.aiAccessEnabled,
      updatedAt: now,
    );

    // 附件与旧标签在事务外读取，避免在事务内使用同一连接造成阻塞。
    final fileIds = await _attachmentFiles(document.id);
    final db = _database.db;
    await db.transaction((txn) async {
      final documentDao = KnowledgeDocumentDao(txn);
      final tagDao = KnowledgeTagDao(txn);
      final versionDao = KnowledgeVersionDao(txn);
      final attachmentDao = KnowledgeAttachmentDao(txn);
      final relationDao = KnowledgeRelationDao(txn);

      await documentDao.update(updated);
      final tagIds = await _resolveTagIds(tagDao, input.tagNames);
      await tagDao.setDocumentTags(document.id, tagIds, at: now);
      final version = _buildVersion(
        document: updated,
        versionId: IdUtils.next(),
        versionNumber: updated.revision,
        source: _versionSourceOf(input.sourceType),
        changeSummary: input.changeSummary,
        createdAt: now,
        categoryName: category.name,
        tagNames: _normalizedTagNames(input.tagNames),
        fileIds: fileIds,
      );
      await versionDao.insert(version);
      await attachmentDao.snapshotForVersion(
        versionId: version.id,
        fileIds: fileIds,
      );
      await _saveRelations(
        relationDao: relationDao,
        documentId: document.id,
        input: input,
      );
      await KnowledgeDraftDao(txn).deleteByDocument(document.id);
      await versionDao.pruneOldVersions(document.id, _versionRetention());
    });
    return updated;
  }

  /// 仅更新标记类字段（收藏、置顶、AI 读取、归档），不产生版本。
  Future<void> updateFlags(
    String documentId, {
    bool? isFavorite,
    bool? isPinned,
    bool? aiAccessEnabled,
    bool? isArchived,
  }) async {
    await _documentDao.updateFlags(
      documentId,
      isFavorite: isFavorite,
      isPinned: isPinned,
      aiAccessEnabled: aiAccessEnabled,
      isArchived: isArchived,
    );
  }

  /// 记录阅读（不修改 updated_at）。
  Future<void> recordView(String documentId) async {
    await _documentDao.recordView(documentId, DateTime.now());
  }

  /// 软删除文档，并清理对应草稿。
  Future<void> delete(String documentId) async {
    await _documentDao.softDelete(documentId, DateTime.now());
    await _draftDao.deleteByDocument(documentId);
  }

  Future<void> restoreDocument(String documentId) async {
    await _documentDao.restore(documentId);
  }

  /// 恢复历史版本：写入新版本，不覆盖原版本。
  Future<KnowledgeDocument> restoreVersion({
    required KnowledgeDocument document,
    required KnowledgeVersion version,
    String? changeSummary,
  }) async {
    final categoryId = await _resolveCategoryForRestore(
      version.categoryIdSnapshot,
    );
    final restoredCategory = await _categoryDao.findById(categoryId);
    final now = DateTime.now();
    final content = version.contentSnapshot;
    final restored = document.copyWith(
      categoryId: categoryId,
      title: version.titleSnapshot,
      summary: () => version.summarySnapshot,
      content: content,
      documentType: KnowledgeDocumentType.fromWire(
        version.documentTypeSnapshot,
      ),
      codeLanguage: () => version.codeLanguageSnapshot,
      metadata: version.metadataSnapshot,
      revision: document.revision + 1,
      contentHash: () =>
          HashUtils.sha256OfText('${version.titleSnapshot}\n$content'),
      // 恢复版本不自动开启 AI 读取权限。
      aiAccessEnabled: document.aiAccessEnabled,
      updatedAt: now,
    );

    final db = _database.db;
    await db.transaction((txn) async {
      final documentDao = KnowledgeDocumentDao(txn);
      final versionDao = KnowledgeVersionDao(txn);
      final attachmentDao = KnowledgeAttachmentDao(txn);
      final tagDao = KnowledgeTagDao(txn);

      await documentDao.update(restored);
      final tagIds = await _resolveTagIds(tagDao, version.tagsSnapshot);
      await tagDao.setDocumentTags(document.id, tagIds, at: now);
      final newVersion = _buildVersion(
        document: restored,
        versionId: IdUtils.next(),
        versionNumber: restored.revision,
        source: KnowledgeVersionSource.restore,
        changeSummary: changeSummary ?? '恢复至版本 v${version.versionNumber}',
        createdAt: now,
        categoryName: restoredCategory?.name,
        tagNames: version.tagsSnapshot,
        fileIds: version.attachmentsSnapshot,
        restoredFromVersionId: version.id,
      );
      await versionDao.insert(newVersion);
      await attachmentDao.snapshotForVersion(
        versionId: newVersion.id,
        fileIds: version.attachmentsSnapshot,
      );
      await KnowledgeDraftDao(txn).deleteByDocument(document.id);
      await versionDao.pruneOldVersions(document.id, _versionRetention());
    });
    return restored;
  }

  Future<List<KnowledgeVersion>> versions(String documentId) =>
      _versionDao.listByDocument(documentId);

  /// 结构化字段 -> Markdown 正文（故障案例 / 操作手册）。
  static String buildStructuredMarkdown(
    KnowledgeDocumentType type,
    Map<String, dynamic> metadata,
    String content,
  ) {
    final buffer = StringBuffer();
    String value(String key) {
      final raw = metadata[key];
      if (raw == null) return '';
      if (raw is List) return raw.map((item) => '$item').join('、');
      return '$raw'.trim();
    }

    void section(String title, String key) {
      final text = value(key);
      if (text.isEmpty) return;
      buffer
        ..writeln('## $title')
        ..writeln()
        ..writeln(text)
        ..writeln();
    }

    if (type == KnowledgeDocumentType.incident) {
      section('故障现象', 'symptom');
      section('影响范围', 'impact');
      section('排查过程', 'investigation');
      section('根本原因', 'root_cause');
      section('解决方案', 'solution');
      section('后续优化措施', 'follow_up');
    } else if (type == KnowledgeDocumentType.runbook) {
      section('操作目的', 'purpose');
      section('适用环境', 'environment');
      section('前置条件', 'prerequisites');
      section('操作步骤', 'steps');
      section('验证方式', 'verification');
      section('风险说明', 'risks');
      section('回滚方案', 'rollback');
    } else if (type == KnowledgeDocumentType.checklist) {
      final items = metadata['items'];
      if (items is List && items.isNotEmpty) {
        buffer
          ..writeln('## 检查清单')
          ..writeln();
        for (final item in items) {
          buffer.writeln('- [ ] $item');
        }
        buffer.writeln();
      }
    }
    if (content.trim().isNotEmpty) {
      buffer
        ..writeln('## 详细说明')
        ..writeln()
        ..writeln(content.trim());
    }
    return buffer.toString().trim();
  }

  // ------------------------------------------------------------ 内部方法

  Future<List<String>?> _resolveCategoryIds(
    String? categoryId, {
    required bool includeDescendants,
  }) async {
    if (categoryId == null || categoryId.isEmpty) return null;
    if (!includeDescendants) return <String>[categoryId];
    return _categoryDao.descendantIds(categoryId);
  }

  Future<List<String>> _resolveTagIds(
    KnowledgeTagDao tagDao,
    List<String> names,
  ) async {
    final unique = <String>{};
    for (final name in names) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) continue;
      unique.add(trimmed);
      if (unique.length >= AppConstants.maxKnowledgeTags) break;
    }
    final ids = <String>[];
    for (final name in unique) {
      final tag = await tagDao.ensure(name);
      ids.add(tag.id);
    }
    return ids;
  }

  Future<List<String>> _attachmentFiles(String documentId) async {
    final attachments = await _attachmentDao.listByDocument(documentId);
    return attachments.map((item) => item.fileId).toList(growable: false);
  }

  List<String> _normalizedTagNames(List<String> names) {
    final unique = <String>[];
    final seen = <String>{};
    for (final name in names) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) continue;
      final normalized = trimmed.toLowerCase();
      if (!seen.add(normalized)) continue;
      unique.add(trimmed);
      if (unique.length >= AppConstants.maxKnowledgeTags) break;
    }
    return unique;
  }

  /// 构造版本快照。
  ///
  /// 该方法是纯函数：所有数据由调用方在事务外读取后传入，
  /// 避免在 SQLite 事务内使用同一连接执行查询造成阻塞。
  KnowledgeVersion _buildVersion({
    required KnowledgeDocument document,
    required String versionId,
    required int versionNumber,
    required KnowledgeVersionSource source,
    required DateTime createdAt,
    required List<String> tagNames,
    required List<String> fileIds,
    String? categoryName,
    String? changeSummary,
    String? restoredFromVersionId,
  }) {
    return KnowledgeVersion(
      id: versionId,
      documentId: document.id,
      versionNumber: versionNumber,
      titleSnapshot: document.title,
      summarySnapshot: document.summary,
      contentSnapshot: document.content,
      documentTypeSnapshot: document.documentType.wire,
      contentFormatSnapshot: document.contentFormat,
      codeLanguageSnapshot: document.codeLanguage,
      categoryIdSnapshot: document.categoryId,
      categoryNameSnapshot: categoryName,
      tagsSnapshot: tagNames,
      metadataSnapshot: document.metadata,
      attachmentsSnapshot: fileIds,
      contentHash: document.contentHash,
      changeSummary: changeSummary,
      sourceType: source,
      restoredFromVersionId: restoredFromVersionId,
      createdAt: createdAt,
    );
  }

  Future<void> _saveRelations({
    required KnowledgeRelationDao relationDao,
    required String documentId,
    required KnowledgeDocumentInput input,
  }) async {
    for (final assetId in input.assetIds) {
      await relationDao.upsertAsset(documentId: documentId, assetId: assetId);
    }
    for (final taskId in input.taskIds) {
      await relationDao.upsertTask(documentId: documentId, taskId: taskId);
    }
    for (final instanceId in input.taskInstanceIds) {
      await relationDao.upsertInstance(
        documentId: documentId,
        instanceId: instanceId,
      );
    }
  }

  Future<String> _resolveCategoryForRestore(String? categoryId) async {
    if (categoryId != null && categoryId.isNotEmpty) {
      final category = await _categoryDao.findById(categoryId);
      if (category != null) return category.id;
    }
    // 原分类已不存在时回到兜底分类，并提示调用方（由页面提示用户重新选择）。
    final other = await _categoryDao.findOther();
    if (other != null) return other.id;
    throw const AppException(AppErrorType.validation, '原分类已不存在，请重新选择分类后再恢复');
  }

  KnowledgeVersionSource _versionSourceOf(KnowledgeSourceType source) {
    switch (source) {
      case KnowledgeSourceType.aiGenerated:
      case KnowledgeSourceType.aiMessage:
        return KnowledgeVersionSource.aiUpdate;
      case KnowledgeSourceType.markdownImport:
      case KnowledgeSourceType.textImport:
      case KnowledgeSourceType.restoredBackup:
        return KnowledgeVersionSource.import;
      case KnowledgeSourceType.manual:
        return KnowledgeVersionSource.manual;
    }
  }

  String _validateTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '文档标题不能为空');
    }
    if (trimmed.length > AppConstants.maxKnowledgeTitleLength) {
      throw const AppException(
        AppErrorType.validation,
        '标题不能超过 ${AppConstants.maxKnowledgeTitleLength} 个字符',
      );
    }
    return trimmed;
  }

  String _validateContent(String content) {
    if (content.length > AppConstants.maxKnowledgeContentLength) {
      throw const AppException(
        AppErrorType.validation,
        '正文超过 ${AppConstants.maxKnowledgeContentLength} 字符上限',
      );
    }
    return content;
  }

  String? _normalizeSummary(String? summary, String content) {
    final value = summary?.trim() ?? '';
    if (value.isNotEmpty) {
      return value.length > AppConstants.maxKnowledgeSummaryLength
          ? '${value.substring(0, AppConstants.maxKnowledgeSummaryLength)}…'
          : value;
    }
    final plain = content
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'[#>*`_\-|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.isEmpty) return null;
    return plain.length <= 120 ? plain : '${plain.substring(0, 120)}…';
  }

  String? _emptyToNull(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 供调试：把结构化字段序列化为可读 JSON（不写库）。
  static String metadataPreview(Map<String, dynamic> metadata) =>
      const JsonEncoder.withIndent('  ').convert(metadata);
}
