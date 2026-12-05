import '../../../../core/utils/date_time_utils.dart';

/// 附件文件存储状态。
enum KnowledgeFileStatus {
  pending('pending', '待处理'),
  available('available', '可用'),
  missing('missing', '文件缺失'),
  deleting('deleting', '删除中'),
  error('error', '异常');

  const KnowledgeFileStatus(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeFileStatus fromWire(String? value) => KnowledgeFileStatus
      .values
      .firstWhere((item) => item.wire == value, orElse: () => pending);
}

/// 知识附件文件（文件本体在沙盒目录，SQLite 只存元数据）。
class KnowledgeFile {
  const KnowledgeFile({
    required this.id,
    required this.storagePath,
    required this.originalName,
    required this.fileSizeBytes,
    required this.sha256,
    required this.createdAt,
    required this.updatedAt,
    this.mimeType,
    this.extension,
    this.isSensitive = false,
    this.storageStatus = KnowledgeFileStatus.pending,
  });

  final String id;

  /// 相对沙盒路径，不保存绝对路径。
  final String storagePath;

  final String originalName;
  final String? mimeType;
  final String? extension;
  final int fileSizeBytes;
  final String sha256;
  final bool isSensitive;
  final KnowledgeFileStatus storageStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displaySize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'storage_path': storagePath,
    'original_name': originalName,
    'mime_type': mimeType,
    'extension': extension,
    'file_size_bytes': fileSizeBytes,
    'sha256': sha256,
    'is_sensitive': isSensitive ? 1 : 0,
    'storage_status': storageStatus.wire,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory KnowledgeFile.fromMap(Map<String, Object?> map) {
    return KnowledgeFile(
      id: map['id'] as String,
      storagePath: (map['storage_path'] as String?) ?? '',
      originalName: (map['original_name'] as String?) ?? '',
      mimeType: map['mime_type'] as String?,
      extension: map['extension'] as String?,
      fileSizeBytes: (map['file_size_bytes'] as int?) ?? 0,
      sha256: (map['sha256'] as String?) ?? '',
      isSensitive: (map['is_sensitive'] as int? ?? 0) == 1,
      storageStatus: KnowledgeFileStatus.fromWire(
        map['storage_status'] as String?,
      ),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}

/// 文档与附件的关联。
class KnowledgeAttachment {
  const KnowledgeAttachment({
    required this.id,
    required this.documentId,
    required this.fileId,
    required this.createdAt,
    this.displayName,
    this.sortOrder = 0,
    this.file,
  });

  final String id;
  final String documentId;
  final String fileId;
  final String? displayName;
  final int sortOrder;
  final DateTime createdAt;

  /// 关联查询时带回的文件元数据。
  final KnowledgeFile? file;

  String get name => displayName?.trim().isNotEmpty == true
      ? displayName!.trim()
      : (file?.originalName ?? '附件');
}

/// 知识与资产的关系类型。
enum KnowledgeAssetRelationType {
  reference('reference', '参考'),
  maintenance('maintenance', '维护'),
  deployment('deployment', '部署'),
  incident('incident', '故障'),
  runbook('runbook', '操作手册'),
  other('other', '其他');

  const KnowledgeAssetRelationType(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeAssetRelationType fromWire(String? value) =>
      KnowledgeAssetRelationType.values.firstWhere(
        (item) => item.wire == value,
        orElse: () => reference,
      );
}

/// 知识与任务（定义或执行记录）的关系类型。
enum KnowledgeTaskRelationType {
  reference('reference', '参考'),
  runbook('runbook', '操作手册'),
  incident('incident', '故障处理'),
  followUp('follow_up', '后续跟进'),
  other('other', '其他');

  const KnowledgeTaskRelationType(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeTaskRelationType fromWire(String? value) =>
      KnowledgeTaskRelationType.values.firstWhere(
        (item) => item.wire == value,
        orElse: () => reference,
      );
}

/// 知识关联条目（仅保存关联 ID 与说明）。
class KnowledgeRelation {
  const KnowledgeRelation({
    required this.id,
    required this.documentId,
    required this.targetId,
    required this.createdAt,
    this.relationType = 'reference',
    this.description,
    this.updatedAt,
  });

  final String id;
  final String documentId;
  final String targetId;
  final String relationType;
  final String? description;
  final DateTime createdAt;
  final DateTime? updatedAt;

  Map<String, Object?> toMap({bool withUpdatedAt = false}) {
    final map = <String, Object?>{
      'id': id,
      'document_id': documentId,
      'relation_type': relationType,
      'description': description,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
    };
    if (withUpdatedAt) {
      map['updated_at'] = DateTimeUtils.toUtcMs(updatedAt ?? createdAt);
    }
    return map;
  }
}
