import '../../../../core/utils/date_time_utils.dart';

/// 一次资产识别批次。
///
/// 用于审计「这张截图识别出了什么、最终导入了几条」，
/// 不保存原始图片与完整 OCR 文本，避免把敏感信息长期留在数据库里。
class AssetImportBatch {
  const AssetImportBatch({
    required this.id,
    required this.source,
    required this.ocrEngine,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.tokenCount = 0,
    this.rowCount = 0,
    this.assetCount = 0,
    this.importedCount = 0,
    this.warnings = const <String>[],
  });

  final String id;

  /// 图片来源：`camera` / `gallery`。
  final String source;

  /// OCR 引擎标识，例如 `mlkit_zh`。
  final String ocrEngine;

  final int tokenCount;
  final int rowCount;
  final int assetCount;
  final int importedCount;

  /// `draft` / `imported` / `cancelled`。
  final String status;
  final List<String> warnings;
  final DateTime createdAt;
  final DateTime updatedAt;

  static const String statusDraft = 'draft';
  static const String statusImported = 'imported';
  static const String statusCancelled = 'cancelled';

  AssetImportBatch copyWith({
    int? importedCount,
    String? status,
    List<String>? warnings,
    DateTime? updatedAt,
  }) {
    return AssetImportBatch(
      id: id,
      source: source,
      ocrEngine: ocrEngine,
      tokenCount: tokenCount,
      rowCount: rowCount,
      assetCount: assetCount,
      importedCount: importedCount ?? this.importedCount,
      status: status ?? this.status,
      warnings: warnings ?? this.warnings,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'source': source,
      'ocr_engine': ocrEngine,
      'token_count': tokenCount,
      'row_count': rowCount,
      'asset_count': assetCount,
      'imported_count': importedCount,
      'status': status,
      'warnings': warnings.isEmpty ? null : warnings.join('\n'),
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'updated_at': DateTimeUtils.toUtcMs(updatedAt),
    };
  }

  factory AssetImportBatch.fromMap(Map<String, Object?> map) {
    final rawWarnings = map['warnings'] as String?;
    return AssetImportBatch(
      id: map['id'] as String,
      source: (map['source'] as String?) ?? 'gallery',
      ocrEngine: (map['ocr_engine'] as String?) ?? 'unknown',
      tokenCount: (map['token_count'] as int?) ?? 0,
      rowCount: (map['row_count'] as int?) ?? 0,
      assetCount: (map['asset_count'] as int?) ?? 0,
      importedCount: (map['imported_count'] as int?) ?? 0,
      status: (map['status'] as String?) ?? statusDraft,
      warnings: rawWarnings == null || rawWarnings.isEmpty
          ? const <String>[]
          : rawWarnings.split('\n'),
      createdAt: DateTimeUtils.fromUtcMs(map['created_at'] as int),
      updatedAt: DateTimeUtils.fromUtcMs(map['updated_at'] as int),
    );
  }
}
