import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';

/// 备份记录。
class BackupRecord {
  const BackupRecord({
    required this.id,
    required this.operationType,
    required this.backupType,
    required this.backupFormatVersion,
    required this.appVersion,
    required this.status,
    required this.startedAt,
    this.databaseSchemaVersion,
    this.fileName,
    this.fileSizeBytes,
    this.fileSha256,
    this.isEncrypted = true,
    this.itemCount = const <String, int>{},
    this.errorMessage,
    this.completedAt,
    this.notificationStatus = 'pending',
    this.notificationError,
    this.resultJson,
  });

  final String id;
  final String operationType;
  final String backupType;
  final int backupFormatVersion;
  final int? databaseSchemaVersion;
  final String appVersion;
  final String? fileName;
  final int? fileSizeBytes;
  final String? fileSha256;
  final bool isEncrypted;
  final Map<String, int> itemCount;
  final String status;
  final String? errorMessage;
  final DateTime startedAt;
  final DateTime? completedAt;

  /// 恢复后的通知同步状态：pending / synced / failed / skipped。
  ///
  /// 与业务数据恢复结果分开记录，避免「数据已恢复、通知需重试」被误报为失败。
  final String notificationStatus;
  final String? notificationError;

  /// 恢复细节（实际导入/跳过数量、附件与派生数据结果），JSON 字符串。
  final String? resultJson;

  int get totalItems => itemCount.values.fold(0, (sum, value) => sum + value);

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'operation_type': operationType,
    'backup_type': backupType,
    'backup_format_version': backupFormatVersion,
    'database_schema_version': databaseSchemaVersion,
    'app_version': appVersion,
    'file_name': fileName,
    'file_size_bytes': fileSizeBytes,
    'file_sha256': fileSha256,
    'is_encrypted': isEncrypted ? 1 : 0,
    'item_count_json': jsonEncode(itemCount),
    'status': status,
    'error_message': errorMessage,
    'notification_status': notificationStatus,
    'notification_error': notificationError,
    'result_json': resultJson,
    'started_at': DateTimeUtils.toUtcMs(startedAt),
    'completed_at': completedAt == null
        ? null
        : DateTimeUtils.toUtcMs(completedAt!),
  };

  factory BackupRecord.fromMap(Map<String, Object?> map) {
    final completedAt = map['completed_at'] as int?;
    Map<String, int> counts = <String, int>{};
    final raw = map['item_count_json'] as String?;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          counts = decoded.map(
            (key, value) => MapEntry('$key', value is num ? value.toInt() : 0),
          );
        }
      } on Object {
        counts = <String, int>{};
      }
    }
    return BackupRecord(
      id: map['id'] as String,
      operationType: (map['operation_type'] as String?) ?? 'export',
      backupType: (map['backup_type'] as String?) ?? 'business_data',
      backupFormatVersion: (map['backup_format_version'] as int?) ?? 1,
      databaseSchemaVersion: map['database_schema_version'] as int?,
      appVersion: (map['app_version'] as String?) ?? '',
      fileName: map['file_name'] as String?,
      fileSizeBytes: map['file_size_bytes'] as int?,
      fileSha256: map['file_sha256'] as String?,
      isEncrypted: (map['is_encrypted'] as int? ?? 1) == 1,
      itemCount: counts,
      status: (map['status'] as String?) ?? 'pending',
      errorMessage: map['error_message'] as String?,
      startedAt: DateTimeUtils.fromUtcMs(map['started_at'] as int),
      completedAt: completedAt == null
          ? null
          : DateTimeUtils.fromUtcMs(completedAt),
      notificationStatus: (map['notification_status'] as String?) ?? 'pending',
      notificationError: map['notification_error'] as String?,
      resultJson: map['result_json'] as String?,
    );
  }
}
