import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';

/// 知识文档类型（与分类相互独立）。
enum KnowledgeDocumentType {
  note('note', '笔记'),
  command('command', '常用命令'),
  script('script', '脚本'),
  runbook('runbook', '操作手册'),
  incident('incident', '故障案例'),
  tutorial('tutorial', '技术教程'),
  reference('reference', '参考资料'),
  checklist('checklist', '检查清单');

  const KnowledgeDocumentType(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeDocumentType fromWire(String? value) => KnowledgeDocumentType
      .values
      .firstWhere((item) => item.wire == value, orElse: () => note);
}

/// 文档创建来源。
enum KnowledgeSourceType {
  manual('manual', '手动创建'),
  aiGenerated('ai_generated', 'AI 生成'),
  aiMessage('ai_message', 'AI 对话保存'),
  markdownImport('markdown_import', 'Markdown 导入'),
  textImport('text_import', '文本导入'),
  restoredBackup('restored_backup', '备份恢复');

  const KnowledgeSourceType(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeSourceType fromWire(String? value) => KnowledgeSourceType
      .values
      .firstWhere((item) => item.wire == value, orElse: () => manual);
}

/// 知识文档。
///
/// 设计要点：
/// - [revision] 用于并发冲突检测，正式保存后与版本号一致；
/// - [aiAccessEnabled] 默认关闭，用户可主动开启；
/// - 归档与软删除文档不参与 AI 查询。
class KnowledgeDocument {
  const KnowledgeDocument({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.summary,
    this.content = '',
    this.documentType = KnowledgeDocumentType.note,
    this.contentFormat = 'markdown',
    this.codeLanguage,
    this.metadata = const <String, dynamic>{},
    this.sourceType = KnowledgeSourceType.manual,
    this.sourceSessionId,
    this.sourceMessageId,
    this.sourceUrl,
    this.revision = 1,
    this.contentHash,
    this.isFavorite = false,
    this.isPinned = false,
    this.aiAccessEnabled = false,
    this.isArchived = false,
    this.sortOrder = 0,
    this.viewCount = 0,
    this.lastViewedAt,
    this.deletedAt,
  });

  final String id;
  final String categoryId;
  final String title;
  final String? summary;
  final String content;
  final KnowledgeDocumentType documentType;
  final String contentFormat;
  final String? codeLanguage;

  /// 结构化扩展字段（故障案例、操作手册等）。
  final Map<String, dynamic> metadata;

  final KnowledgeSourceType sourceType;
  final String? sourceSessionId;
  final String? sourceMessageId;
  final String? sourceUrl;
  final int revision;
  final String? contentHash;
  final bool isFavorite;
  final bool isPinned;
  final bool aiAccessEnabled;
  final bool isArchived;
  final int sortOrder;
  final int viewCount;
  final DateTime? lastViewedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// 是否参与 AI 检索。
  bool get isAiReadable => aiAccessEnabled && !isArchived && !isDeleted;

  String get displaySummary {
    final value = summary?.trim();
    if (value != null && value.isNotEmpty) return value;
    final plain = content
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'[#>*`_\-|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.length <= 80) return plain;
    return '${plain.substring(0, 80)}…';
  }

  KnowledgeDocument copyWith({
    String? categoryId,
    String? title,
    String? Function()? summary,
    String? content,
    KnowledgeDocumentType? documentType,
    String? contentFormat,
    String? Function()? codeLanguage,
    Map<String, dynamic>? metadata,
    KnowledgeSourceType? sourceType,
    String? Function()? sourceSessionId,
    String? Function()? sourceMessageId,
    String? Function()? sourceUrl,
    int? revision,
    String? Function()? contentHash,
    bool? isFavorite,
    bool? isPinned,
    bool? aiAccessEnabled,
    bool? isArchived,
    int? sortOrder,
    int? viewCount,
    DateTime? Function()? lastViewedAt,
    DateTime? updatedAt,
    DateTime? Function()? deletedAt,
  }) {
    return KnowledgeDocument(
      id: id,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      summary: summary != null ? summary() : this.summary,
      content: content ?? this.content,
      documentType: documentType ?? this.documentType,
      contentFormat: contentFormat ?? this.contentFormat,
      codeLanguage: codeLanguage != null ? codeLanguage() : this.codeLanguage,
      metadata: metadata ?? this.metadata,
      sourceType: sourceType ?? this.sourceType,
      sourceSessionId: sourceSessionId != null
          ? sourceSessionId()
          : this.sourceSessionId,
      sourceMessageId: sourceMessageId != null
          ? sourceMessageId()
          : this.sourceMessageId,
      sourceUrl: sourceUrl != null ? sourceUrl() : this.sourceUrl,
      revision: revision ?? this.revision,
      contentHash: contentHash != null ? contentHash() : this.contentHash,
      isFavorite: isFavorite ?? this.isFavorite,
      isPinned: isPinned ?? this.isPinned,
      aiAccessEnabled: aiAccessEnabled ?? this.aiAccessEnabled,
      isArchived: isArchived ?? this.isArchived,
      sortOrder: sortOrder ?? this.sortOrder,
      viewCount: viewCount ?? this.viewCount,
      lastViewedAt: lastViewedAt != null ? lastViewedAt() : this.lastViewedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'category_id': categoryId,
    'title': title,
    'summary': summary,
    'content': content,
    'document_type': documentType.wire,
    'content_format': contentFormat,
    'code_language': codeLanguage,
    'metadata_json': jsonEncode(metadata),
    'source_type': sourceType.wire,
    'source_session_id': sourceSessionId,
    'source_message_id': sourceMessageId,
    'source_url': sourceUrl,
    'revision': revision,
    'content_hash': contentHash,
    'is_favorite': isFavorite ? 1 : 0,
    'is_pinned': isPinned ? 1 : 0,
    'ai_access_enabled': aiAccessEnabled ? 1 : 0,
    'is_archived': isArchived ? 1 : 0,
    'sort_order': sortOrder,
    'view_count': viewCount,
    'last_viewed_at': lastViewedAt == null
        ? null
        : DateTimeUtils.toUtcMs(lastViewedAt!),
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
    'deleted_at': deletedAt == null ? null : DateTimeUtils.toUtcMs(deletedAt!),
  };

  factory KnowledgeDocument.fromMap(Map<String, Object?> map) {
    return KnowledgeDocument(
      id: map['id'] as String,
      categoryId: (map['category_id'] as String?) ?? 'other',
      title: (map['title'] as String?) ?? '',
      summary: map['summary'] as String?,
      content: (map['content'] as String?) ?? '',
      documentType: KnowledgeDocumentType.fromWire(
        map['document_type'] as String?,
      ),
      contentFormat: (map['content_format'] as String?) ?? 'markdown',
      codeLanguage: map['code_language'] as String?,
      metadata: _decodeMetadata(map['metadata_json'] as String?),
      sourceType: KnowledgeSourceType.fromWire(map['source_type'] as String?),
      sourceSessionId: map['source_session_id'] as String?,
      sourceMessageId: map['source_message_id'] as String?,
      sourceUrl: map['source_url'] as String?,
      revision: (map['revision'] as int?) ?? 1,
      contentHash: map['content_hash'] as String?,
      isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
      isPinned: (map['is_pinned'] as int? ?? 0) == 1,
      aiAccessEnabled: (map['ai_access_enabled'] as int? ?? 0) == 1,
      isArchived: (map['is_archived'] as int? ?? 0) == 1,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      viewCount: (map['view_count'] as int?) ?? 0,
      lastViewedAt: _parseDate(map['last_viewed_at']),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
      deletedAt: _parseDate(map['deleted_at']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is int) return DateTimeUtils.fromUtcMs(value);
    return null;
  }

  static Map<String, dynamic> _decodeMetadata(String? raw) {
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
