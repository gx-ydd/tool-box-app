import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/schema_v5.dart';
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
///
/// 语义（V3.3.1）：
/// - [imported] 实际新增成功的记录数（不含被跳过的重复记录）；
/// - [skipped] 因主键已存在而跳过的记录数；
/// - [failed] 整体恢复模式下为空：任何必要数据失败都会整体回滚并抛出异常；
/// - [warnings] 数据已恢复但需要用户注意的项（附件/通知/FTS）。
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.restoredFiles = 0,
    this.skippedFiles = 0,
    this.failedFiles = 0,
    this.warnings = const <String>[],
    this.status = 'success',
    this.notificationsSynced = true,
    this.ftsRebuilt = false,
  });

  final Map<String, int> imported;
  final Map<String, int> skipped;
  final Map<String, int> failed;
  final int restoredFiles;
  final int skippedFiles;
  final int failedFiles;
  final List<String> warnings;

  /// `success` 或 `partial_success`。
  final String status;
  final bool notificationsSynced;
  final bool ftsRebuilt;

  int get importedTotal => imported.values.fold(0, (sum, value) => sum + value);

  int get skippedTotal => skipped.values.fold(0, (sum, value) => sum + value);

  int get failedTotal => failed.values.fold(0, (sum, value) => sum + value);

  bool get isPartial => status == 'partial_success';

  String get summary {
    final buffer = StringBuffer('已合并 $importedTotal 条记录');
    if (skippedTotal > 0) buffer.write('，跳过已存在 $skippedTotal 条');
    if (restoredFiles > 0) buffer.write('，恢复附件 $restoredFiles 个');
    if (skippedFiles > 0) buffer.write('，附件已存在 $skippedFiles 个');
    if (failedFiles > 0) buffer.write('，附件失败 $failedFiles 个');
    if (isPartial) buffer.write('（部分成功，请查看提示）');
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

/// 备份策略清单。
///
/// 「新增数据库表时必须经过备份策略完整性测试」（见
/// `test/business_backup_restore_test.dart` 中的策略完整性用例）：
/// 任何新建表都必须在此明确归类，否则测试失败。
class BusinessBackupPolicy {
  BusinessBackupPolicy._();

  /// 普通业务备份表（顺序即恢复顺序，满足外键依赖）。
  static const List<String> businessTables = <String>[
    'task_categories',
    'tasks',
    'task_instances',
    'task_action_logs',
    'assets',
    'asset_import_batches',
    'asset_task_links',
    'asset_renewal_records',
    'knowledge_categories',
    'knowledge_category_favorites',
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

  /// MFA 独立备份，禁止进入普通业务备份。
  static const Set<String> mfaTables = <String>{
    'mfa_accounts',
    'mfa_categories',
    'asset_mfa_relations',
  };

  /// 可重建数据：由业务表派生，恢复后重建，绝不直接导入。
  static const Set<String> rebuildableTables = <String>{'knowledge_search_fts'};

  /// 运行时/临时数据：不备份。
  static const Set<String> transientTables = <String>{
    'sqlite_sequence',
    'android_metadata',
  };

  /// 全部已归类表名（含 MFA 与派生表）。
  static Set<String> get allKnownTables => <String>{
    ...businessTables,
    ...mfaTables,
    ...rebuildableTables,
  };
}

/// 普通业务数据加密备份与合并恢复。
///
/// 边界：
/// - **不包含** MFA 密钥、MFA 元数据、AI API Key、安全存储内容；
/// - 默认加密（AES-256-GCM + PBKDF2）；
/// - 默认合并恢复：按主键跳过已存在记录，绝不整库覆盖；
/// - 恢复后重新注册任务通知（系统通知状态不随备份迁移）。
///
/// 一致性策略（V3.3.1）：
/// - 恢复前完成版本、结构、字段、附件路径/大小/SHA256 预检查；
/// - 数据库写入在**单个事务**内完成，任一必要数据失败整体回滚；
/// - 附件先写入临时目录并逐个校验，提交到正式目录后再次校验；
/// - 状态区分 success / partial_success / failed，通知同步结果单独记录；
/// - 全文检索索引在恢复后重建，不导入旧设备的索引数据。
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
  static const List<String> tables = BusinessBackupPolicy.businessTables;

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
      notificationStatus: 'skipped',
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
            'size': bytes.length,
            'sha256': HashUtils.sha256Hex(bytes),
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
          notificationStatus: 'skipped',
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
          notificationStatus: 'skipped',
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

  /// 合并恢复：预检查 → 附件暂存 → 单事务写库 → 提交附件 → 重建索引/通知。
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
      notificationStatus: 'pending',
    );
    await _recordDao.insert(record);
    final recordId = record.id;
    final fileName = file.path.split(Platform.pathSeparator).last;

    _StagingAttachments? staging;
    try {
      // ---------- 1. 文件与密码 ----------
      final bytes = await _readFile(file);
      final document = _decodeDocument(bytes);
      final payload = await _decryptBytes(bytes, password, document);

      final rawTables = payload['tables'];
      if (rawTables is! Map) {
        throw const AppException(AppErrorType.validation, '备份内容缺少数据表');
      }
      final files = payload['attachment_files'];

      // ---------- 2. 预检查（不写任何数据） ----------
      await _precheckDocument(document, rawTables);
      final attachmentPlan = _precheckAttachments(files);

      // ---------- 3. 附件暂存并逐个校验 ----------
      staging = await _stageAttachments(attachmentPlan);

      // ---------- 4. 单事务写库：任一必要数据失败整体回滚 ----------
      final imported = <String, int>{};
      final skipped = <String, int>{};
      await _db.transaction((txn) async {
        for (final table in tables) {
          final rows = rawTables[table];
          if (rows is! List || rows.isEmpty) continue;
          if (!await _tableExists(table, executor: txn)) {
            throw AppException(
              AppErrorType.validation,
              '当前版本缺少数据表「$table」，无法恢复该备份',
            );
          }
          final pkColumns = await _primaryKeys(txn, table);
          if (pkColumns.isEmpty) {
            throw AppException(
              AppErrorType.validation,
              '数据表「$table」没有主键，无法安全合并恢复',
            );
          }
          var okCount = 0;
          var skipCount = 0;
          for (final raw in rows) {
            if (raw is! Map) {
              throw AppException(
                AppErrorType.validation,
                '备份中「$table」存在格式不正确的记录，已停止恢复',
              );
            }
            final values = raw.map((key, value) => MapEntry('$key', value));
            final exists = await _rowExists(txn, table, values, pkColumns);
            if (exists) {
              skipCount++;
              continue;
            }
            try {
              await txn.insert(table, values);
              okCount++;
            } on DatabaseException catch (error) {
              throw AppException(
                AppErrorType.database,
                _insertErrorMessage(table, error),
                detail: _redactError(error),
              );
            }
          }
          if (okCount > 0) imported[table] = okCount;
          if (skipCount > 0) skipped[table] = skipCount;
        }

        // 旧 AI 操作计划可能在恢复后指向已变化的数据，不允许保留为可执行状态。
        await txn.rawUpdate(
          "UPDATE ai_task_operations SET status = 'expired' "
          "WHERE status IN ('pending_confirmation', 'executing')",
        );
      });

      // ---------- 5. 提交附件（数据库已提交，失败只影响附件） ----------
      final fileOutcome = await _commitAttachments(staging);
      staging = null;

      // ---------- 6. 派生数据：全文索引重建（不导入旧索引） ----------
      var ftsRebuilt = false;
      final warnings = <String>[];
      try {
        await KnowledgeFts.rebuild(_db);
        ftsRebuilt = KnowledgeFts.supported;
      } on Object catch (error) {
        warnings.add('知识库全文索引重建失败，重新打开应用后会自动再试');
        LoggerUtils.w('恢复后重建全文索引失败：$error');
      }

      // ---------- 7. 通知重新注册（失败与数据恢复分开记录） ----------
      var notificationsSynced = false;
      String? notificationError;
      try {
        await _afterRestore();
        notificationsSynced = true;
      } on Object catch (error) {
        notificationError = _redactError(error);
        warnings.add('备份数据已恢复，但本地提醒需要重新同步（可在设置中手动校准）');
        LoggerUtils.w('恢复后同步通知失败：$error');
      }

      if (fileOutcome.failed > 0) {
        warnings.add('有 ${fileOutcome.failed} 个附件未能写入，相关文档的附件可能暂时无法打开');
      }

      final status = (fileOutcome.failed == 0 && notificationsSynced)
          ? 'success'
          : 'partial_success';
      final result = BackupRestoreResult(
        imported: imported,
        skipped: skipped,
        failed: const <String, int>{},
        restoredFiles: fileOutcome.restored,
        skippedFiles: fileOutcome.skipped,
        failedFiles: fileOutcome.failed,
        warnings: warnings,
        status: status,
        notificationsSynced: notificationsSynced,
        ftsRebuilt: ftsRebuilt,
      );

      await _recordDao.update(
        BackupRecord(
          id: recordId,
          operationType: 'restore',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          fileName: fileName,
          itemCount: imported,
          status: status,
          startedAt: startedAt,
          completedAt: DateTime.now(),
          notificationStatus: notificationsSynced ? 'synced' : 'failed',
          notificationError: notificationError,
          resultJson: jsonEncode(<String, Object?>{
            'imported': imported,
            'skipped': skipped,
            'attachments': <String, Object?>{
              'restored': fileOutcome.restored,
              'skipped': fileOutcome.skipped,
              'failed': fileOutcome.failed,
            },
            'fts_rebuilt': ftsRebuilt,
            'warnings': warnings,
          }),
        ),
      );
      return result;
    } on Object catch (error) {
      // 事务已回滚；清理暂存附件，避免临时文件残留。
      await staging?.discard();
      await _recordDao.update(
        BackupRecord(
          id: recordId,
          operationType: 'restore',
          backupType: backupType,
          backupFormatVersion: AppConstants.businessBackupFormatVersion,
          databaseSchemaVersion: AppConstants.databaseVersion,
          appVersion: AppConstants.appVersion,
          fileName: fileName,
          status: 'failed',
          errorMessage: _redactError(error),
          startedAt: startedAt,
          completedAt: DateTime.now(),
          notificationStatus: 'skipped',
        ),
      );
      if (error is AppException) rethrow;
      throw AppException(AppErrorType.unknown, '恢复失败：$error');
    }
  }

  Future<List<BackupRecord>> records({int limit = 20}) =>
      _recordDao.recent(limit: limit);

  // ------------------------------------------------------------ 预检查

  /// 版本、表结构、字段类型与外键顺序检查。
  Future<void> _precheckDocument(
    Map<String, Object?> document,
    Map<dynamic, dynamic> rawTables,
  ) async {
    final fileFormatVersion = (document['format_version'] as int?) ?? 1;
    if (fileFormatVersion > AppConstants.businessBackupFormatVersion) {
      throw const AppException(
        AppErrorType.validation,
        '备份文件来自更新版本的应用，请升级后再恢复',
      );
    }
    final fileSchemaVersion = document['database_schema_version'];
    if (fileSchemaVersion is int &&
        fileSchemaVersion > AppConstants.databaseVersion) {
      throw AppException(
        AppErrorType.validation,
        '备份来自更高版本的数据库（v$fileSchemaVersion），'
        '当前应用为 v${AppConstants.databaseVersion}，请升级后再恢复',
      );
    }

    final unknownTables = <String>[];
    for (final key in rawTables.keys) {
      final table = '$key';
      if (BusinessBackupPolicy.mfaTables.contains(table)) {
        throw const AppException(
          AppErrorType.validation,
          '备份包含 MFA 敏感表，已拒绝导入。请使用「虚拟 MFA → 加密备份」恢复',
        );
      }
      if (!BusinessBackupPolicy.allKnownTables.contains(table)) {
        unknownTables.add(table);
      }
    }
    if (unknownTables.isNotEmpty) {
      throw AppException(
        AppErrorType.validation,
        '备份包含当前版本无法识别的数据表：${unknownTables.join('、')}，已停止恢复',
      );
    }

    for (final entry in rawTables.entries) {
      final table = '${entry.key}';
      if (!tables.contains(table)) continue;
      final rows = entry.value;
      if (rows is! List) {
        throw AppException(AppErrorType.validation, '备份中「$table」的数据格式不正确');
      }
      if (rows.isEmpty) continue;
      if (!await _tableExists(table)) {
        throw AppException(
          AppErrorType.validation,
          '当前版本缺少数据表「$table」，无法恢复该备份',
        );
      }
      final columns = await _columnInfo(_db, table);
      final knownColumns = columns.map((item) => item.name).toSet();
      for (final raw in rows) {
        if (raw is! Map) {
          throw AppException(AppErrorType.validation, '备份中「$table」存在格式不正确的记录');
        }
        final rowKeys = raw.keys.map((key) => '$key').toSet();
        final extra = rowKeys.difference(knownColumns);
        if (extra.isNotEmpty) {
          throw AppException(
            AppErrorType.validation,
            '备份中「$table」包含当前版本不存在的字段：${extra.join('、')}',
          );
        }
        final missingRequired = columns
            .where(
              (column) =>
                  column.notNull &&
                  !column.hasDefault &&
                  !column.primaryKey &&
                  !rowKeys.contains(column.name),
            )
            .map((column) => column.name)
            .toList();
        if (missingRequired.isNotEmpty) {
          throw AppException(
            AppErrorType.validation,
            '备份中「$table」缺少必填字段：${missingRequired.join('、')}',
          );
        }
      }
    }
  }

  /// 附件路径、大小与校验和预检查；只读取条目信息，不落盘。
  List<_AttachmentEntry> _precheckAttachments(Object? rawFiles) {
    if (rawFiles == null) return const <_AttachmentEntry>[];
    if (rawFiles is! List) {
      throw const AppException(AppErrorType.validation, '备份附件列表格式不正确');
    }
    final entries = <_AttachmentEntry>[];
    var totalBytes = 0;
    for (final item in rawFiles) {
      if (item is! Map) {
        throw const AppException(AppErrorType.validation, '备份附件条目格式不正确');
      }
      final path = (item['storage_path'] as String?)?.trim() ?? '';
      final encoded = item['bytes_base64'] as String?;
      if (path.isEmpty || encoded == null) {
        throw const AppException(AppErrorType.validation, '备份附件缺少路径或内容');
      }
      if (path.startsWith('/') ||
          path.contains('..') ||
          path.contains('\\') ||
          path.contains(':')) {
        throw const AppException(AppErrorType.validation, '备份附件路径不合法，已拒绝恢复');
      }
      final Uint8List bytes;
      try {
        bytes = base64Decode(encoded);
      } on Object {
        throw const AppException(
          AppErrorType.validation,
          '备份附件内容损坏（Base64 非法）',
        );
      }
      if (bytes.isEmpty) {
        throw const AppException(AppErrorType.validation, '备份附件内容为空');
      }
      if (bytes.length > AppConstants.maxKnowledgeAttachmentBytes) {
        throw const AppException(AppErrorType.validation, '备份附件超过单文件大小上限');
      }
      totalBytes += bytes.length;
      if (totalBytes > AppConstants.maxBackupFileBytes) {
        throw const AppException(AppErrorType.validation, '备份附件总量超过上限');
      }
      final declaredSize = (item['size'] as num?)?.toInt();
      if (declaredSize != null && declaredSize != bytes.length) {
        throw const AppException(AppErrorType.validation, '备份附件大小校验失败，文件可能已损坏');
      }
      final declaredHash = (item['sha256'] as String?)?.toLowerCase();
      final actualHash = HashUtils.sha256Hex(bytes);
      if (declaredHash != null &&
          declaredHash.isNotEmpty &&
          declaredHash != actualHash) {
        throw const AppException(
          AppErrorType.validation,
          '备份附件 SHA256 校验失败，文件可能已损坏',
        );
      }
      entries.add(
        _AttachmentEntry(path: path, bytes: bytes, sha256: actualHash),
      );
    }
    return entries;
  }

  // ------------------------------------------------------------ 附件

  /// 把附件写入临时目录，校验成功后才允许提交。
  Future<_StagingAttachments> _stageAttachments(
    List<_AttachmentEntry> entries,
  ) async {
    final root = await _fileStorage.subDirectory(
      FileStorageService.backupDirName,
    );
    final temp = Directory(
      '${root.path}${Platform.pathSeparator}restore_staging_${IdUtils.next()}',
    );
    await temp.create(recursive: true);
    final staged = <_StagedFile>[];
    try {
      for (final entry in entries) {
        final target = File(
          '${temp.path}${Platform.pathSeparator}${staged.length}.bin',
        );
        await target.writeAsBytes(entry.bytes, flush: true);
        // 落盘后再校验一次，避免磁盘问题导致的静默损坏。
        final written = await target.readAsBytes();
        if (written.length != entry.bytes.length ||
            HashUtils.sha256Hex(written) != entry.sha256) {
          throw const AppException(AppErrorType.validation, '附件写入后校验失败，已停止恢复');
        }
        staged.add(_StagedFile(entry: entry, file: target));
      }
      return _StagingAttachments(directory: temp, files: staged);
    } on Object {
      await _deleteQuietly(temp);
      rethrow;
    }
  }

  /// 把暂存附件移动到正式目录。
  Future<_FileOutcome> _commitAttachments(_StagingAttachments staging) async {
    var restored = 0;
    var skipped = 0;
    var failed = 0;
    for (final item in staging.files) {
      try {
        final target = await _fileStorage.resolve(item.entry.path);
        if (await target.exists()) {
          skipped++;
          continue;
        }
        await target.parent.create(recursive: true);
        // 暂存与正式目录可能跨设备，使用「复制 + 校验 + 删除」保证可回退。
        await item.file.copy(target.path);
        final written = await target.readAsBytes();
        if (HashUtils.sha256Hex(written) != item.entry.sha256) {
          await _deleteQuietly(target);
          failed++;
          continue;
        }
        restored++;
      } on Object catch (error) {
        failed++;
        LoggerUtils.w('恢复附件失败：$error');
      }
    }
    await staging.discard();
    return _FileOutcome(restored: restored, skipped: skipped, failed: failed);
  }

  // ------------------------------------------------------------ 内部方法

  Future<Map<String, Object?>> _decrypt(File file, String password) async {
    final bytes = await _readFile(file);
    final document = _decodeDocument(bytes);
    return _decryptBytes(bytes, password, document);
  }

  Future<Map<String, Object?>> _decryptBytes(
    Uint8List bytes,
    String password,
    Map<String, Object?> document,
  ) async {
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

  Future<List<_ColumnInfo>> _columnInfo(
    DatabaseExecutor executor,
    String table,
  ) async {
    final rows = await executor.rawQuery('PRAGMA table_info("$table")');
    return rows
        .map(
          (row) => _ColumnInfo(
            name: row['name'] as String,
            notNull: (row['notnull'] as int? ?? 0) == 1,
            hasDefault: row['dflt_value'] != null,
            primaryKey: (row['pk'] as int? ?? 0) > 0,
          ),
        )
        .toList(growable: false);
  }

  Future<List<String>> _primaryKeys(
    DatabaseExecutor executor,
    String table,
  ) async {
    final columns = await _columnInfo(executor, table);
    return columns
        .where((column) => column.primaryKey)
        .map((column) => column.name)
        .toList(growable: false);
  }

  Future<bool> _rowExists(
    DatabaseExecutor executor,
    String table,
    Map<String, Object?> values,
    List<String> pkColumns,
  ) async {
    final clauses = <String>[];
    final args = <Object?>[];
    for (final column in pkColumns) {
      if (!values.containsKey(column)) return false;
      clauses.add('$column = ?');
      args.add(values[column]);
    }
    final rows = await executor.query(
      table,
      columns: <String>[pkColumns.first],
      where: clauses.join(' AND '),
      whereArgs: args,
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  String _insertErrorMessage(String table, DatabaseException error) {
    final text = error.toString().toLowerCase();
    if (text.contains('unique')) {
      return '表「$table」存在唯一约束冲突，已停止恢复以保护现有数据';
    }
    if (text.contains('foreign key')) {
      return '表「$table」存在外键约束失败，备份数据可能不完整，已停止恢复';
    }
    if (text.contains('not null')) {
      return '表「$table」存在缺少必填字段的记录，已停止恢复';
    }
    if (text.contains('check constraint')) {
      return '表「$table」存在不符合取值约束的记录，已停止恢复';
    }
    return '表「$table」写入失败，已停止恢复';
  }

  Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      if (await entity.exists()) {
        await entity.delete(recursive: true);
      }
    } on Object {
      // 清理失败不影响一致性结论。
    }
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

class _ColumnInfo {
  const _ColumnInfo({
    required this.name,
    required this.notNull,
    required this.hasDefault,
    required this.primaryKey,
  });

  final String name;
  final bool notNull;
  final bool hasDefault;
  final bool primaryKey;
}

class _AttachmentEntry {
  const _AttachmentEntry({
    required this.path,
    required this.bytes,
    required this.sha256,
  });

  final String path;
  final Uint8List bytes;
  final String sha256;
}

class _StagedFile {
  const _StagedFile({required this.entry, required this.file});

  final _AttachmentEntry entry;
  final File file;
}

class _StagingAttachments {
  const _StagingAttachments({required this.directory, required this.files});

  final Directory directory;
  final List<_StagedFile> files;

  Future<void> discard() async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } on Object {
      // 忽略清理失败。
    }
  }
}

class _FileOutcome {
  const _FileOutcome({
    required this.restored,
    required this.skipped,
    required this.failed,
  });

  final int restored;
  final int skipped;
  final int failed;
}
