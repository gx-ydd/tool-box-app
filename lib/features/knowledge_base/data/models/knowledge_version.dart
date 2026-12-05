import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';
import 'knowledge_document.dart';

/// 历史版本快照来源。
enum KnowledgeVersionSource {
  manual('manual', '手动保存'),
  aiUpdate('ai_update', 'AI 修改'),
  restore('restore', '历史恢复'),
  import('import', '导入');

  const KnowledgeVersionSource(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeVersionSource fromWire(String? value) =>
      KnowledgeVersionSource.values.firstWhere(
        (item) => item.wire == value,
        orElse: () => manual,
      );
}

/// 知识文档历史版本。
class KnowledgeVersion {
  const KnowledgeVersion({
    required this.id,
    required this.documentId,
    required this.versionNumber,
    required this.titleSnapshot,
    required this.contentSnapshot,
    required this.documentTypeSnapshot,
    required this.contentFormatSnapshot,
    required this.createdAt,
    this.summarySnapshot,
    this.codeLanguageSnapshot,
    this.categoryIdSnapshot,
    this.categoryNameSnapshot,
    this.tagsSnapshot = const <String>[],
    this.metadataSnapshot = const <String, dynamic>{},
    this.attachmentsSnapshot = const <String>[],
    this.contentHash,
    this.changeSummary,
    this.sourceType = KnowledgeVersionSource.manual,
    this.restoredFromVersionId,
  });

  final String id;
  final String documentId;
  final int versionNumber;
  final String titleSnapshot;
  final String? summarySnapshot;
  final String contentSnapshot;
  final String documentTypeSnapshot;
  final String contentFormatSnapshot;
  final String? codeLanguageSnapshot;
  final String? categoryIdSnapshot;
  final String? categoryNameSnapshot;
  final List<String> tagsSnapshot;

  /// 结构化字段快照（故障案例、操作手册）。
  final Map<String, dynamic> metadataSnapshot;
  final List<String> attachmentsSnapshot;
  final String? contentHash;
  final String? changeSummary;
  final KnowledgeVersionSource sourceType;
  final String? restoredFromVersionId;
  final DateTime createdAt;

  /// 版本内容摘要，用于版本列表展示。
  String get previewText {
    final plain = contentSnapshot
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'[#>*`_\-|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.length <= 90) return plain;
    return '${plain.substring(0, 90)}…';
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'document_id': documentId,
    'version_number': versionNumber,
    'title_snapshot': titleSnapshot,
    'summary_snapshot': summarySnapshot,
    'content_snapshot': contentSnapshot,
    'document_type_snapshot': documentTypeSnapshot,
    'content_format_snapshot': contentFormatSnapshot,
    'code_language_snapshot': codeLanguageSnapshot,
    'category_id_snapshot': categoryIdSnapshot,
    'category_name_snapshot': categoryNameSnapshot,
    'tags_snapshot_json': jsonEncode(tagsSnapshot),
    'metadata_snapshot_json': jsonEncode(metadataSnapshot),
    'attachments_snapshot_json': jsonEncode(attachmentsSnapshot),
    'content_hash': contentHash,
    'change_summary': changeSummary,
    'source_type': sourceType.wire,
    'restored_from_version_id': restoredFromVersionId,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
  };

  factory KnowledgeVersion.fromMap(Map<String, Object?> map) {
    return KnowledgeVersion(
      id: map['id'] as String,
      documentId: map['document_id'] as String,
      versionNumber: (map['version_number'] as int?) ?? 1,
      titleSnapshot: (map['title_snapshot'] as String?) ?? '',
      summarySnapshot: map['summary_snapshot'] as String?,
      contentSnapshot: (map['content_snapshot'] as String?) ?? '',
      documentTypeSnapshot:
          (map['document_type_snapshot'] as String?) ?? 'note',
      contentFormatSnapshot:
          (map['content_format_snapshot'] as String?) ?? 'markdown',
      codeLanguageSnapshot: map['code_language_snapshot'] as String?,
      categoryIdSnapshot: map['category_id_snapshot'] as String?,
      categoryNameSnapshot: map['category_name_snapshot'] as String?,
      tagsSnapshot: _decodeStringList(map['tags_snapshot_json'] as String?),
      metadataSnapshot: _decodeMap(map['metadata_snapshot_json'] as String?),
      attachmentsSnapshot: _decodeStringList(
        map['attachments_snapshot_json'] as String?,
      ),
      contentHash: map['content_hash'] as String?,
      changeSummary: map['change_summary'] as String?,
      sourceType: KnowledgeVersionSource.fromWire(
        map['source_type'] as String?,
      ),
      restoredFromVersionId: map['restored_from_version_id'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
    );
  }

  static List<String> _decodeStringList(String? raw) => _decodeList(raw);

  static List<String> _decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((item) => '$item').toList(growable: false);
      }
    } on Object {
      return const <String>[];
    }
    return const <String>[];
  }

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } on Object {
      return <String, dynamic>{};
    }
    return <String, dynamic>{};
  }
}

/// 编辑草稿（自动保存，不生成正式历史版本）。
class KnowledgeDraft {
  const KnowledgeDraft({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.documentId,
    this.baseRevision,
    this.categoryId,
    this.title = '',
    this.summary,
    this.content = '',
    this.documentType = KnowledgeDocumentType.note,
    this.metadata = const <String, dynamic>{},
    this.tags = const <String>[],
    this.attachments = const <String>[],
  });

  final String id;
  final String? documentId;
  final int? baseRevision;
  final String? categoryId;
  final String title;
  final String? summary;
  final String content;
  final KnowledgeDocumentType documentType;
  final Map<String, dynamic> metadata;

  /// 草稿标签（标签名称列表）。
  final List<String> tags;

  /// 草稿附件引用（文件 ID 列表）。
  final List<String> attachments;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isEmpty =>
      title.trim().isEmpty &&
      content.trim().isEmpty &&
      tags.isEmpty &&
      attachments.isEmpty;

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'document_id': documentId,
    'base_revision': baseRevision,
    'category_id': categoryId,
    'title': title,
    'summary': summary,
    'content': content,
    'document_type': documentType.wire,
    'metadata_json': jsonEncode(metadata),
    'tags_json': jsonEncode(tags),
    'attachments_json': jsonEncode(attachments),
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory KnowledgeDraft.fromMap(Map<String, Object?> map) {
    return KnowledgeDraft(
      id: map['id'] as String,
      documentId: map['document_id'] as String?,
      baseRevision: map['base_revision'] as int?,
      categoryId: map['category_id'] as String?,
      title: (map['title'] as String?) ?? '',
      summary: map['summary'] as String?,
      content: (map['content'] as String?) ?? '',
      documentType: KnowledgeDocumentType.fromWire(
        map['document_type'] as String?,
      ),
      metadata: KnowledgeVersion._decodeMap(map['metadata_json'] as String?),
      tags: KnowledgeVersion._decodeList(map['tags_json'] as String?),
      attachments: KnowledgeVersion._decodeList(
        map['attachments_json'] as String?,
      ),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}
