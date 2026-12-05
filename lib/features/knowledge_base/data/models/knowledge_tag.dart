import '../../../../core/utils/date_time_utils.dart';

/// 知识标签（无层级，可被多个文档复用）。
class KnowledgeTag {
  const KnowledgeTag({
    required this.id,
    required this.name,
    required this.normalizedName,
    required this.createdAt,
    required this.updatedAt,
    this.color,
    this.description,
  });

  final String id;
  final String name;
  final String normalizedName;
  final String? color;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  static String normalize(String name) =>
      name.replaceAll(RegExp(r'\s+'), '').toLowerCase();

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'name': name,
    'normalized_name': normalizedName,
    'color': color,
    'description': description,
    'created_at': DateTimeUtils.toUtcMs(createdAt),
    'updated_at': DateTimeUtils.toUtcMs(updatedAt),
  };

  factory KnowledgeTag.fromMap(Map<String, Object?> map) {
    return KnowledgeTag(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      normalizedName: (map['normalized_name'] as String?) ?? '',
      color: map['color'] as String?,
      description: map['description'] as String?,
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}

/// 带使用次数的标签，用于标签云与筛选。
class KnowledgeTagUsage {
  const KnowledgeTagUsage({required this.tag, required this.documentCount});

  final KnowledgeTag tag;
  final int documentCount;
}
