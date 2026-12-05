import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/security/encryption_service.dart';
import '../../../../core/services/file_storage_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';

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
    );
  }
}

/// 备份文件预览信息。
class BackupPreview {
  const BackupPreview({
    required this.formatVersion,
    required this.appVersion,
    required this.createdAt,
    required this.itemCount,
    required this.fileSizeBytes,
    required this.sha256,
  });

  final int formatVersion;
  final String appVersion;
  final DateTime createdAt;
  final Map<String, int> itemCount;
  final int fileSizeBytes;
  final String sha256;

  int get totalItems => itemCount.values.fold(0, (sum, value) => sum + value);
}

/// 恢复结果。
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.restoredFiles = 0,
  });

  final Map<String, int> imported;
  final Map<String, int> skipped;
  final Map<String, int> failed;
  final int restoredFiles;

  int get importedTotal => imported.values.fold(0, (sum, value) => sum + value);

  int get skippedTotal => skipped.values.fold(0, (sum, value) => sum + value);

  int get failedTotal => failed.values.fold(0, (sum, value) => sum + value);

  String get summary {
    final buffer = StringBuffer('已合并 $importedTotal 条记录');
    if (skippedTotal > 0) buffer.write('，跳过重复 $skippedTotal 条');
    if (failedTotal > 0) buffer.write('，失败 $failedTotal 条');
    if (restoredFiles > 0) buffer.write('，恢复附件 $restoredFiles 个');
    return buffer.toString();
  }
}

/// 备份记录访问对象。
class BackupRecordDao {
  BackupRecordDao(this._db);

  final Database _db;

  static const String table = 'backup_records';

  Future<void> insert(BackupRecord record) async {
    await _db.insert(table, record.toMap());
  }

  Future<void> update(BackupRecord record) async {
    await _db.update(
      table,
      record.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[record.id],
    );
  }

  Future<List<BackupRecord>> recent({int limit = 20}) async {
    final rows = await _db.query(
      table,
      orderBy: 'started_at DESC',
      limit: limit,
    );
    return rows.map(BackupRecord.fromMap).toList(growable: false);
  }

  Future<BackupRecord?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BackupRecord.fromMap(rows.first);
  }
}

/// 普通业务数据加密备份与合并恢复。
///
/// 边界：
/// - **不包含** MFA 密钥、MFA 元数据、AI API Key、安全存储内容；
/// - 默认加密（AES-256-GCM + PBKDF2）；
/// - 默认合并恢复：按主键跳过已存在记录，绝不整库覆盖；
/// - 恢复后重新注册任务通知（系统通知状态不随备份迁移）。
class BusinessBackupService {
  BusinessBackupService({
    required Database database,
    required FileStorageService fileStorage,
    required EncryptionService encryptionService,
    required BackupRecordDao recordDao,
    required Future<void> Function() afterRestore,
  }) : _db = database,
       _fileStorage = fileStorage,
       _encryptionService = encryptionService,
       _recordDao = recordDao,
       _afterRestore = afterRestore;

  final Database _db;
  final FileStorageService _fileStorage;
  final EncryptionService _encryptionService;
  final BackupRecordDao _recordDao;
  final Future<void> Function() _afterRestore;

  static const String format = 'ops_backup';
  static const String backupType = 'business_data';

  /// 纳入备份的业务表（顺序即恢复顺序，满足外键依赖）。
  ///
  /// 明确排除：MFA 相关表、tool 偏好以外的敏感数据。
  static const List<String> tables = <String>[
    'task_categories',
    'tasks',
    'task_instances',
    'task_action_logs',
    'assets',
    'asset_import_batches',
    'asset_task_links',
    'asset_renewal_records',
    'knowledge_categories',
    'knowledge_documents',
    'knowledge_tags',
    'knowledge_document_tags',
    'knowledge_document_versions',
    'knowledge_drafts',
    'knowledge_files',
    'knowledge_document_attachments',
    'knowledge_version_attachments',
    'knowledge_asset_relations',
    'knowledge_task_relations',
    'knowledge_task_instance_relations',
    'knowledge_document_links',
    'chat_sessions',
    'chat_messages',
    'ai_task_operations',
    'tool_favorites',
    'tool_usage_stats',
    'tool_module_preferences',
    'ssl_check_records',
    'network_check_records',
    'backup_records',
  ];

  /// 导出加密备份。
  Future<File> export({required String password}) async {
    _validatePassword(password);
    final startedAt = DateTime.now();
    final record = BackupRecord(
      id: IdUtils.next(),
      operationType: 'export',
      backupType: backupType,
      backupFormatVersion: AppConstants.businessBackupFormatVersion,
      databaseSchemaVersion: AppConstants.databaseVersion,
      appVersion: AppConstants.appVersion,
      status: 'processing',
      startedAt: startedAt,
    );
    await _recordDao.insert(record);

    try {
      final counts = <String, int>{};
      final data = <String, Object?>{};
      var totalBytes = 0;
      for (final table in tables) {
        if (!await _tableExists(table)) continue;
        final rows = await _db.query(table);
        data[table] = rows;
        counts[table] = rows.length;
      }

      final files = <Map<String, Object?>>[];
      if (await _tableExists('knowledge_files')) {
        final rows = await _db.query(
          'knowledge_files',
          where: "storage_status = 'available'",
        );
        for (final row in rows) {
          final path = row['storage_path'] as String?;
          if (path == null) continue;
          final bytes = await _fileStorage.readBytes(path);
          if (bytes == null) continue;
          if (bytes.length > AppConstants.maxKnowledgeAttachmentBytes) continue;
          totalBytes += bytes.length;
          if (totalBytes > AppConstants.maxBackupFileBytes) {
            throw const AppException(
              AppErrorType.validation,
              '附件总量超过备份上限，请先清理历史附件后重试',
            );
          }
          files.add(<String, Object?>{
            'storage_path': path,
            'bytes_base64': base64Encode(bytes),
          });
        }
      }
      counts['knowledge_attachments'] = files.length;

      final payload = utf8.encode(
        jsonEncode(<String, Object?>{
          'database_schema_version': AppConstants.databaseVersion,
          'tables': data,
          'attachment_files': files,
        }),
      );
      final createdAt = DateTime.now();
      final encrypted = _encryptionService.encrypt(
        plaintext: payload,
        password: password,
        aad: _buildAad(
          formatVersion: AppConstants.businessBackupFormatVersion,
          createdAt: createdAt,
          totalItems: counts.values.fold(0, (sum, value) => sum + value),
        ),
      );
      final document = <String, Object?>{
        'format': format,
        'format_version': AppConstants.businessBackupFormatVersion,
        'backup_type': backupType,
        'app_version': AppConstants.appVersion,
        'created_at': DateTimeUtils.toUtcMs(createdAt),
        'database_schema_version': AppConstants.databaseVersion,
        'item_count': counts,
        'encryption': encrypted.header.toJson(),
        'ciphertext': encrypted.ciphertextBase64,
        'authentication_tag': encrypted.tagBase64,
      };
      final bytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(document),
      );
      final relative = await _fileStorage.saveBytes(
        subdirectory: FileStorageService.backupDirName,
        fileName: 'ops_backup_${_timestamp(createdAt)}.opsbak',
        bytes: bytes,
      );
      final file = await _fileStorage.resolve(relative);
      final sha256 = HashUtils.sha256Hex(bytes);

      await _recordDao.update(
        BackupRecord(
          id: record.id,
          operationType: 'export',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          fileName: file.path.split(Platform.pathSeparator).last,
          fileSizeBytes: bytes.length,
          fileSha256: sha256,
          itemCount: counts,
          status: 'success',
          startedAt: startedAt,
          completedAt: DateTime.now(),
        ),
      );
      return file;
    } on Object catch (error) {
      await _recordDao.update(
        BackupRecord(
          id: record.id,
          operationType: 'export',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          status: 'failed',
          errorMessage: _redactError(error),
          startedAt: startedAt,
          completedAt: DateTime.now(),
        ),
      );
      if (error is AppException) rethrow;
      throw AppException(AppErrorType.unknown, '备份失败：$error');
    }
  }

  /// 读取备份文件信息（不申请密码，仅解析文件头）。
  Future<BackupPreview> inspect(File file) async {
    final bytes = await _readFile(file);
    final document = _decodeDocument(bytes);
    final counts = _itemCount(document);
    return BackupPreview(
      formatVersion: (document['format_version'] as int?) ?? 1,
      appVersion: (document['app_version'] as String?) ?? '未知',
      createdAt: DateTimeUtils.fromUtcMs((document['created_at'] as int?) ?? 0),
      itemCount: counts,
      fileSizeBytes: bytes.length,
      sha256: HashUtils.sha256Hex(bytes),
    );
  }

  /// 解密并预览（用于「验证备份密码」与「预览恢复数量」）。
  Future<({BackupPreview preview, Map<String, Object?> payload})> verify({
    required File file,
    required String password,
  }) async {
    final preview = await inspect(file);
    final payload = await _decrypt(file, password);
    return (preview: preview, payload: payload);
  }

  /// 合并恢复：单事务写入，失败整体回滚。
  Future<BackupRestoreResult> restore({
    required File file,
    required String password,
  }) async {
    final startedAt = DateTime.now();
    final record = BackupRecord(
      id: IdUtils.next(),
      operationType: 'restore',
      backupType: backupType,
      backupFormatVersion: AppConstants.businessBackupFormatVersion,
      databaseSchemaVersion: AppConstants.databaseVersion,
      appVersion: AppConstants.appVersion,
      status: 'processing',
      startedAt: startedAt,
    );
    await _recordDao.insert(record);

    try {
      final payload = await _decrypt(file, password);
      final rawTables = payload['tables'];
      if (rawTables is! Map) {
        throw const AppException(AppErrorType.validation, '备份内容缺少数据表');
      }
      final files = payload['attachment_files'];

      final imported = <String, int>{};
      final skipped = <String, int>{};
      final failed = <String, int>{};

      await _db.transaction((txn) async {
        for (final table in tables) {
          final rows = rawTables[table];
          if (rows is! List) continue;
          if (!await _tableExists(table, executor: txn)) continue;
          var ok = 0;
          var skip = 0;
          var fail = 0;
          for (final row in rows) {
            if (row is! Map) {
              fail++;
              continue;
            }
            final values = row.map((key, value) => MapEntry('$key', value));
            final id = values['id'];
            if (id is String) {
              final existing = await txn.query(
                table,
                columns: <String>['id'],
                where: 'id = ?',
                whereArgs: <Object?>[id],
                limit: 1,
              );
              if (existing.isNotEmpty) {
                skip++;
                continue;
              }
            }
            try {
              await txn.insert(
                table,
                values,
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
              ok++;
            } on Object catch (error) {
              fail++;
              LoggerUtils.w('恢复表 $table 行失败：$error');
            }
          }
          if (ok > 0) imported[table] = ok;
          if (skip > 0) skipped[table] = skip;
          if (fail > 0) failed[table] = fail;
        }
      });

      var restoredFiles = 0;
      if (files is List) {
        for (final item in files) {
          if (item is! Map) continue;
          final path = item['storage_path'] as String?;
          final base64Text = item['bytes_base64'] as String?;
          if (path == null || base64Text == null) continue;
          try {
            final exists = await _fileStorage.exists(path);
            if (exists) continue;
            final bytes = base64Decode(base64Text);
            final target = await _fileStorage.resolve(path);
            await target.parent.create(recursive: true);
            await target.writeAsBytes(bytes, flush: true);
            restoredFiles++;
          } on Object catch (error) {
            LoggerUtils.w('恢复附件失败：$error');
          }
        }
      }

      // 恢复后必须重新检查待提醒任务，不能沿用旧设备的通知注册状态。
      await _afterRestore();

      final result = BackupRestoreResult(
        imported: imported,
        skipped: skipped,
        failed: failed,
        restoredFiles: restoredFiles,
      );
      await _recordDao.update(
        BackupRecord(
          id: record.id,
          operationType: 'restore',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          fileName: file.path.split(Platform.pathSeparator).last,
          itemCount: imported,
          status: 'success',
          startedAt: startedAt,
          completedAt: DateTime.now(),
        ),
      );
      return result;
    } on Object catch (error) {
      await _recordDao.update(
        BackupRecord(
          id: record.id,
          operationType: 'restore',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          status: 'failed',
          errorMessage: _redactError(error),
          startedAt: startedAt,
          completedAt: DateTime.now(),
        ),
      );
      if (error is AppException) rethrow;
      throw AppException(AppErrorType.unknown, '恢复失败：$error');
    }
  }

  Future<List<BackupRecord>> records({int limit = 20}) =>
      _recordDao.recent(limit: limit);

  // ------------------------------------------------------------ 内部方法

  Future<Map<String, Object?>> _decrypt(File file, String password) async {
    final bytes = await _readFile(file);
    final document = _decodeDocument(bytes);
    final header = EncryptionHeader.fromJson(
      (document['encryption'] as Map?)?.cast<String, Object?>() ??
          const <String, Object?>{},
    );
    final formatVersion = (document['format_version'] as int?) ?? 1;
    final createdAt = DateTimeUtils.fromUtcMs(
      (document['created_at'] as int?) ?? 0,
    );
    final totalItems = _itemCount(
      document,
    ).values.fold(0, (sum, value) => sum + value);
    final plaintext = _encryptionService.decrypt(
      payload: EncryptedPayload(
        header: header,
        ciphertextBase64: (document['ciphertext'] as String?) ?? '',
        tagBase64: (document['authentication_tag'] as String?) ?? '',
      ),
      password: password,
      aad: _buildAad(
        formatVersion: formatVersion,
        createdAt: createdAt,
        totalItems: totalItems,
      ),
    );
    final decoded = jsonDecode(utf8.decode(plaintext));
    if (decoded is! Map) {
      throw const AppException(AppErrorType.validation, '备份内容格式不正确');
    }
    return decoded.cast<String, Object?>();
  }

  Future<Uint8List> _readFile(File file) async {
    if (!await file.exists()) {
      throw const AppException(AppErrorType.validation, '备份文件不存在');
    }
    final length = await file.length();
    if (length <= 0) {
      throw const AppException(AppErrorType.validation, '备份文件为空');
    }
    if (length > AppConstants.maxBackupFileBytes) {
      throw const AppException(AppErrorType.validation, '备份文件超过大小上限');
    }
    return file.readAsBytes();
  }

  Map<String, Object?> _decodeDocument(Uint8List bytes) {
    final Map<String, Object?> document;
    try {
      document = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    } on Object {
      throw const AppException(AppErrorType.validation, '不是有效的备份文件');
    }
    if (document['format'] != format) {
      throw const AppException(AppErrorType.validation, '备份文件格式不受支持');
    }
    if (document['backup_type'] != backupType) {
      throw const AppException(
        AppErrorType.validation,
        '这是验证器加密备份，请到「虚拟 MFA → 加密备份」中恢复',
      );
    }
    return document;
  }

  Map<String, int> _itemCount(Map<String, Object?> document) {
    final raw = document['item_count'];
    if (raw is! Map) return <String, int>{};
    return raw.map(
      (key, value) => MapEntry('$key', value is num ? value.toInt() : 0),
    );
  }

  Future<bool> _tableExists(String table, {DatabaseExecutor? executor}) async {
    final rows = await (executor ?? _db).rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      <Object?>[table],
    );
    return rows.isNotEmpty;
  }

  List<int> _buildAad({
    required int formatVersion,
    required DateTime createdAt,
    required int totalItems,
  }) => utf8.encode(
    '$format|$formatVersion|$backupType|${AppConstants.appVersion}|'
    '${DateTimeUtils.toUtcMs(createdAt)}|$totalItems',
  );

  void _validatePassword(String password) {
    if (password.trim().length < 8) {
      throw const AppException(
        AppErrorType.validation,
        '备份密码至少 8 位，建议包含大小写字母、数字与符号',
      );
    }
    if (password.length > 128) {
      throw const AppException(AppErrorType.validation, '备份密码过长（上限 128 位）');
    }
  }

  String _timestamp(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}${two(local.month)}${two(local.day)}_'
        '${two(local.hour)}${two(local.minute)}';
  }

  String _redactError(Object error) {
    if (error is AppException) return error.message;
    return '操作失败，请查看日志';
  }
}
