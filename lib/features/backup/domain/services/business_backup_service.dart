import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/schema_v5.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/app_l10n.dart';
import '../../../../core/security/encryption_service.dart';
import '../../../../core/services/file_storage_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/backup_record_dao.dart';
import '../../data/models/backup_preview.dart';
import '../../data/models/backup_record.dart';
import '../../data/models/backup_restore_result.dart';
import '../backup_policy_registry.dart';

// 兼容导出：V3.3.2 起备份模型、DAO 与策略清单拆分到独立文件，
// 旧导入路径（本文件）继续可用，避免一次性修改页面与测试。
export '../../data/dao/backup_record_dao.dart';
export '../../data/models/backup_preview.dart';
export '../../data/models/backup_record.dart';
export '../../data/models/backup_restore_result.dart';
export '../backup_policy_registry.dart';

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

  /// 正在执行的「中断附件续写」任务。
  ///
  /// 启动恢复、回到前台、恢复流程本身都可能同时触发续写；
  /// 同一个暂存目录被两个流程同时处理会重复写入、互相删除临时文件，
  /// 因此这里做进程内互斥，后来者直接等待同一轮的结果（F04）。
  Future<BackupAttachmentRecovery>? _recoveryInFlight;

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
    // 数据库事务是否已提交：决定了异常退出时暂存附件该丢弃还是保留。
    var dbCommitted = false;
    final operationId = IdUtils.next();
    try {
      // 先续写上次被中断的附件（数据库已提交但文件没写完的情况），
      // 避免残留目录被当成「本次恢复」的暂存区。
      await recoverInterruptedAttachments();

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
      staging = await _stageAttachments(
        attachmentPlan,
        operationId: operationId,
      );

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
      // 先把「事务已提交」写进清单：之后即使进程被杀，下次启动也能安全续写。
      dbCommitted = true;
      await staging.markCommitted();
      final fileOutcome = await _commitAttachments(staging);
      staging = null;

      // ---------- 6. 派生数据：全文索引重建（不导入旧索引） ----------
      var ftsRebuilt = false;
      var ftsFailed = false;
      final warnings = <String>[];
      try {
        await KnowledgeFts.rebuild(_db);
        ftsRebuilt = KnowledgeFts.supported;
      } on Object catch (error) {
        // 只有「本应支持 FTS 却重建失败」才算降级；不支持 FTS5 的环境不算失败。
        ftsFailed = KnowledgeFts.supported;
        if (ftsFailed) {
          // 告警文案按当前语言生成，与恢复摘要保持同一语言。
          warnings.add(AppL10n.strings.restoreWarningFtsFailed);
        }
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
        warnings.add(AppL10n.strings.restoreWarningNotifications);
        LoggerUtils.w('恢复后同步通知失败：$error');
      }

      if (fileOutcome.failed > 0) {
        warnings.add(
          AppL10n.strings.restoreWarningAttachmentsFailed(fileOutcome.failed),
        );
      }
      if (fileOutcome.conflicts > 0) {
        // 冲突 = 目标位置已有内容不同的用户文件，按合并语义保留原文件，
        // 但备份里的那份没有落位，必须明确告知而不是算作「已恢复」。
        warnings.add(
          AppL10n.strings.restoreWarningAttachmentConflicts(
            fileOutcome.conflicts,
          ),
        );
      }

      // 状态必须覆盖**每一个**恢复分量（R12）：
      // 业务数据 / 附件 / 全文索引 / 通知。任何一项没完成都不能报 success，
      // 否则用户会以为「全部恢复完整」，实际问题被 warnings 掩盖。
      final status =
          (fileOutcome.failed == 0 &&
              fileOutcome.conflicts == 0 &&
              notificationsSynced &&
              !ftsFailed)
          ? 'success'
          : 'partial_success';
      final result = BackupRestoreResult(
        imported: imported,
        skipped: skipped,
        failed: const <String, int>{},
        restoredFiles: fileOutcome.restored,
        skippedFiles: fileOutcome.skipped,
        failedFiles: fileOutcome.failed,
        conflictFiles: fileOutcome.conflicts,
        warnings: warnings,
        status: status,
        notificationsSynced: notificationsSynced,
        ftsRebuilt: ftsRebuilt,
        ftsFailed: ftsFailed,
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
              'conflicts': fileOutcome.conflicts,
            },
            'fts_rebuilt': ftsRebuilt,
            'fts_failed': ftsFailed,
            'notifications_synced': notificationsSynced,
            'warnings': warnings,
          }),
        ),
      );
      return result;
    } on Object catch (error) {
      // 事务未提交时清理暂存附件；已提交则保留清单与副本，
      // 由下次启动续写，避免「数据库有记录、附件全丢」的孤立状态（F04-7）。
      if (!dbCommitted) {
        await staging?.discard();
      } else {
        LoggerUtils.w('数据库已提交但附件未提交，保留暂存清单等待续写');
      }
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
  ///
  /// 清单里写入三样东西（V3.4.2 / F04）：
  /// - `operation_id`：本次恢复的唯一标识，临时文件名与日志都用它；
  /// - `db_committed`：数据库事务是否已提交。未提交的清单不得被当成正式
  ///   恢复任务执行，否则事务回滚后留下的就是孤立附件；
  /// - 每个文件的 SHA256 与暂存文件名，用于幂等续写与完整性校验。
  Future<_StagingAttachments> _stageAttachments(
    List<_AttachmentEntry> entries, {
    required String operationId,
  }) async {
    final root = await _fileStorage.subDirectory(
      FileStorageService.backupDirName,
    );
    final temp = Directory(
      '${root.path}${Platform.pathSeparator}restore_staging_$operationId',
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
      final staging = _StagingAttachments(
        directory: temp,
        files: staged,
        operationId: operationId,
      );
      // 清单先落盘：数据库提交后若应用被杀掉，下次启动据此续写附件。
      await staging.writeManifest(dbCommitted: false);
      return staging;
    } on Object {
      await _deleteQuietly(temp);
      rethrow;
    }
  }

  /// 恢复被中断的附件写入。
  ///
  /// 数据库提交与附件落盘是两段操作：若应用在两者之间被杀掉，
  /// `knowledge_files` 已经有记录，但文件可能只写了一半。
  /// 暂存目录里保留了 manifest（路径 + SHA256 + 暂存文件名），
  /// 因此下次启动可以**幂等续写**。
  ///
  /// 与 V3.4.1 的差别（F03 / F04）：
  /// - 目标已存在时必须比对 SHA256，一致才算「已恢复」，不一致绝不覆盖；
  /// - 只有「内容是本次备份的前缀」才认定为上次写了一半的副本，允许补齐；
  /// - 写入走目标目录内的独立临时文件 + 校验 + 原子重命名；
  /// - 有失败/冲突时保留清单与暂存副本，全部落位才清理；
  /// - 数据库未提交的清单直接丢弃（回滚后的孤立数据）。
  Future<BackupAttachmentRecovery> recoverInterruptedAttachments() {
    // 同一暂存目录不允许被两个恢复流程同时处理（启动 + 前台恢复可能并发）。
    final running = _recoveryInFlight;
    if (running != null) return running;
    final future = _recoverInterruptedAttachmentsInternal().whenComplete(() {
      _recoveryInFlight = null;
    });
    _recoveryInFlight = future;
    return future;
  }

  Future<BackupAttachmentRecovery>
  _recoverInterruptedAttachmentsInternal() async {
    var restored = 0;
    var skipped = 0;
    var failed = 0;
    var conflicts = 0;
    var discarded = 0;
    try {
      final root = await _fileStorage.subDirectory(
        FileStorageService.backupDirName,
      );
      if (!await root.exists()) {
        return const BackupAttachmentRecovery();
      }
      final dirs = await root
          .list()
          .where((entity) => entity is Directory)
          .cast<Directory>()
          .where((dir) => _dirName(dir).startsWith('restore_staging_'))
          .toList();
      for (final dir in dirs) {
        final manifestFile = File(
          '${dir.path}${Platform.pathSeparator}manifest.json',
        );
        final manifest = await _readStagingManifest(manifestFile);
        if (manifest == null) {
          // 没有 manifest：要么是旧版本残留，要么还没写清单就被中断，
          // 都无法判断文件归属，只能清理暂存副本。
          await _deleteQuietly(dir);
          discarded++;
          continue;
        }
        if (!await _isCommittedRestore(manifest)) {
          // 数据库事务没有提交（或已回滚）：这些文件没有任何记录引用，
          // 继续写入只会产生孤立附件（F04-6/7）。
          LoggerUtils.i('附件恢复：清单未提交或已回滚，清理孤立暂存 ${_dirName(dir)}');
          await _deleteQuietly(dir);
          discarded++;
          continue;
        }
        var dirFailed = 0;
        var dirConflicts = 0;
        for (final item in manifest.entries) {
          final staged = File(
            '${dir.path}${Platform.pathSeparator}${item.stagedName}',
          );
          if (!_isSafeStagedName(item.stagedName) || !await staged.exists()) {
            dirFailed++;
            failed++;
            continue;
          }
          final outcome = await _writeAttachment(
            staged: staged,
            relativePath: item.path,
            sha256: item.sha256,
            operationId: manifest.operationId ?? _dirName(dir),
          );
          switch (outcome) {
            case _AttachmentOutcome.restored:
            case _AttachmentOutcome.completedPartial:
              restored++;
            case _AttachmentOutcome.alreadyPresent:
              skipped++;
            case _AttachmentOutcome.conflict:
              conflicts++;
              dirConflicts++;
            case _AttachmentOutcome.failed:
              dirFailed++;
              failed++;
          }
        }
        // 全部落位才删除暂存目录；有失败或冲突时保留清单与副本，
        // 既便于下次继续，也保住备份里那份唯一可用的副本（F04-11）。
        if (dirFailed == 0 && dirConflicts == 0) {
          await _deleteQuietly(dir);
        }
      }
      if (restored > 0 || failed > 0 || conflicts > 0 || discarded > 0) {
        LoggerUtils.i(
          '附件恢复续写：补齐 $restored 个，跳过 $skipped 个，'
          '冲突 $conflicts 个，失败 $failed 个，清理残留目录 $discarded 个',
        );
      }
    } on Object catch (error) {
      LoggerUtils.w('检查中断附件恢复失败：$error');
    }
    return BackupAttachmentRecovery(
      restored: restored,
      skipped: skipped,
      failed: failed,
      conflicts: conflicts,
      discarded: discarded,
    );
  }

  /// 判断清单对应的数据库事务是否已提交。
  ///
  /// V3.4.2 之前的清单没有 `db_committed` 字段，只能退回「数据库里是否有
  /// 记录引用该路径」判断：有引用才值得续写，否则就是回滚后的孤立文件。
  Future<bool> _isCommittedRestore(_StagingManifest manifest) async {
    final flag = manifest.dbCommitted;
    if (flag != null) return flag;
    final paths = manifest.entries
        .map((item) => item.path)
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
    if (paths.isEmpty) return false;
    try {
      if (!await _tableExists('knowledge_files')) return false;
      final placeholders = List<String>.filled(paths.length, '?').join(',');
      final rows = await _db.rawQuery(
        'SELECT 1 FROM knowledge_files '
        'WHERE storage_path IN ($placeholders) LIMIT 1',
        paths,
      );
      return rows.isNotEmpty;
    } on Object catch (error) {
      LoggerUtils.w('判断附件清单提交状态失败：$error');
      return false;
    }
  }

  Future<_StagingManifest?> _readStagingManifest(File file) async {
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      final files = decoded['files'];
      if (files is! List) return null;
      final entries = <_ManifestEntry>[];
      for (final raw in files) {
        if (raw is! Map) continue;
        final path = raw['path'];
        final sha = raw['sha256'];
        final staged = raw['staged'];
        if (path is! String || sha is! String || staged is! String) continue;
        // 清单来自磁盘，路径与文件名必须先过安全检查再使用（F04-9）。
        if (path.isEmpty || !_isSafeRelativePath(path)) continue;
        if (!_isSafeStagedName(staged)) continue;
        entries.add(
          _ManifestEntry(path: path, sha256: sha, stagedName: staged),
        );
      }
      if (entries.isEmpty) return null;
      return _StagingManifest(
        operationId: decoded['operation_id'] as String?,
        dbCommitted: decoded['db_committed'] as bool?,
        entries: entries,
      );
    } on Object {
      return null;
    }
  }

  /// 清单里的目标路径必须是根目录内的相对路径。
  static bool _isSafeRelativePath(String path) {
    if (path.isEmpty || path.contains('..') || path.contains(':')) return false;
    if (path.startsWith('/') || path.startsWith('\\')) return false;
    if (path.contains('\\')) return false;
    return true;
  }

  /// 清单里的暂存文件名只允许是暂存目录内的普通文件名。
  static bool _isSafeStagedName(String name) {
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') || name.contains('\\') || name.contains('..')) {
      return false;
    }
    return true;
  }

  String _dirName(Directory dir) {
    final parts = dir.path.split(Platform.pathSeparator);
    return parts.isEmpty ? dir.path : parts.last;
  }

  /// 把暂存附件写入正式目录。
  ///
  /// 只有全部文件都「正确恢复 / 确认安全跳过」时才清理暂存目录；
  /// 存在失败或冲突时保留清单，避免丢掉备份里唯一的一份副本。
  Future<_FileOutcome> _commitAttachments(_StagingAttachments staging) async {
    var restored = 0;
    var skipped = 0;
    var failed = 0;
    var conflicts = 0;
    for (final item in staging.files) {
      final outcome = await _writeAttachment(
        staged: item.file,
        relativePath: item.entry.path,
        sha256: item.entry.sha256,
        operationId: staging.operationId,
      );
      switch (outcome) {
        case _AttachmentOutcome.restored:
        case _AttachmentOutcome.completedPartial:
          restored++;
          staging.markState(item.entry.path, _StagingAttachments.restoredState);
        case _AttachmentOutcome.alreadyPresent:
          skipped++;
          staging.markState(item.entry.path, _StagingAttachments.restoredState);
        case _AttachmentOutcome.conflict:
          conflicts++;
          staging.markState(item.entry.path, _StagingAttachments.conflictState);
        case _AttachmentOutcome.failed:
          failed++;
      }
    }
    if (failed == 0 && conflicts == 0) {
      await staging.discard();
    } else {
      // 还有未落位/冲突的文件：保留清单与暂存副本，下次启动继续处理。
      await staging.writeManifest(dbCommitted: true);
      LoggerUtils.w('附件提交未全部完成：失败 $failed 个，冲突 $conflicts 个，已保留暂存清单');
    }
    return _FileOutcome(
      restored: restored,
      skipped: skipped,
      failed: failed,
      conflicts: conflicts,
    );
  }

  /// 单个附件落位：校验目标 → 临时文件 → 校验 → 原子重命名。
  ///
  /// 关键约束（F03）：
  /// - 目标已存在且哈希一致 → 视为已恢复，不重复复制；
  /// - 目标已存在但内容不同 → 用户原有文件，**绝不覆盖**，记为冲突；
  /// - 只有「目标是备份内容的前缀」才认定为上次写了一半的副本，允许补齐；
  /// - 写入使用目标目录内的独立临时文件，校验通过后才重命名；
  /// - 失败时保留暂存副本，不删除用户原有附件。
  Future<_AttachmentOutcome> _writeAttachment({
    required File staged,
    required String relativePath,
    required String sha256,
    required String operationId,
  }) async {
    if (!_isSafeRelativePath(relativePath)) {
      LoggerUtils.w('附件恢复：目标路径不合法，已跳过');
      return _AttachmentOutcome.failed;
    }
    final File target;
    try {
      target = await _fileStorage.resolve(relativePath);
    } on Object {
      return _AttachmentOutcome.failed;
    }

    Uint8List source;
    try {
      source = await staged.readAsBytes();
    } on Object catch (error) {
      LoggerUtils.w('附件恢复：读取暂存副本失败：$error');
      return _AttachmentOutcome.failed;
    }
    if (HashUtils.sha256Hex(source) != sha256) {
      // 暂存副本自身已损坏：保留它，下次由人工或重新恢复处理。
      LoggerUtils.w('附件恢复：暂存副本哈希不一致，保留暂存文件');
      return _AttachmentOutcome.failed;
    }

    final existing = await _hashOf(target);
    var replacingPartial = false;
    if (existing != null) {
      if (existing == sha256) return _AttachmentOutcome.alreadyPresent;
      if (!_isPrefixCopy(await _readOrNull(target), source)) {
        // 内容与备份完全不同：这是用户自己的文件，恢复不得覆盖（F03-4/10）。
        LoggerUtils.w('附件恢复：目标文件已存在且内容不同，保留用户文件');
        return _AttachmentOutcome.conflict;
      }
      replacingPartial = true;
    }

    final tempPath = '${target.path}.restore_$operationId.tmp';
    final temp = File(tempPath);
    try {
      await target.parent.create(recursive: true);
      await temp.writeAsBytes(source, flush: true);
      final written = await temp.readAsBytes();
      if (HashUtils.sha256Hex(written) != sha256) {
        await _deleteQuietly(temp);
        LoggerUtils.w('附件恢复：临时文件校验失败，保留暂存副本');
        return _AttachmentOutcome.failed;
      }
      // 重命名前再确认一次：并发恢复可能已经写了同一个目标。
      final current = await _hashOf(target);
      if (current == sha256) {
        await _deleteQuietly(temp);
        return _AttachmentOutcome.alreadyPresent;
      }
      if (current != null && current != existing) {
        // 目标在写入期间被改成了第三种内容：有人动了它，保留对方文件。
        await _deleteQuietly(temp);
        return _AttachmentOutcome.conflict;
      }
      await temp.rename(target.path);
      final finalHash = await _hashOf(target);
      if (finalHash != sha256) {
        // 刚写入的文件就是我们的副本，校验失败可以安全删除。
        await _deleteQuietly(target);
        LoggerUtils.w('附件恢复：落位后校验失败，已回滚本次写入');
        return _AttachmentOutcome.failed;
      }
      return replacingPartial
          ? _AttachmentOutcome.completedPartial
          : _AttachmentOutcome.restored;
    } on Object catch (error) {
      await _deleteQuietly(temp);
      LoggerUtils.w('恢复附件失败：$error');
      return _AttachmentOutcome.failed;
    }
  }

  Future<String?> _hashOf(File file) async {
    try {
      if (!await file.exists()) return null;
      return HashUtils.sha256Hex(await file.readAsBytes());
    } on Object {
      return null;
    }
  }

  Future<Uint8List?> _readOrNull(File file) async {
    try {
      return await file.readAsBytes();
    } on Object {
      return null;
    }
  }

  /// [existing] 是否只是 [source] 的一段前缀（说明上次复制被中断）。
  static bool _isPrefixCopy(Uint8List? existing, Uint8List source) {
    if (existing == null || existing.isEmpty) return false;
    if (existing.length >= source.length) return false;
    for (var index = 0; index < existing.length; index++) {
      if (existing[index] != source[index]) return false;
    }
    return true;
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
      // AAD 必须用备份文件头记录的版本重建：用当前版本会把升级后的
      // 旧备份判定为「文件已损坏/被篡改」。
      aad: _buildAad(
        formatVersion: formatVersion,
        createdAt: createdAt,
        totalItems: totalItems,
        appVersion:
            (document['app_version'] as String?) ?? AppConstants.appVersion,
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

  /// 构造 AAD。
  ///
  /// 加密用当前应用版本，解密必须用**文件头记录的版本**，
  /// 否则跨版本恢复会因 AAD 不一致而校验失败。
  List<int> _buildAad({
    required int formatVersion,
    required DateTime createdAt,
    required int totalItems,
    String? appVersion,
  }) => utf8.encode(
    '$format|$formatVersion|$backupType|${appVersion ?? AppConstants.appVersion}|'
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
  _StagingAttachments({
    required this.directory,
    required this.files,
    required this.operationId,
  });

  final Directory directory;
  final List<_StagedFile> files;

  /// 本次恢复的唯一标识，用于临时文件名与清单。
  final String operationId;

  /// 已正确落位的附件状态；用于让清单反映进度。
  final Map<String, String> states = <String, String>{};

  static const String restoredState = 'restored';
  static const String conflictState = 'conflict';

  File get manifestFile =>
      File('${directory.path}${Platform.pathSeparator}manifest.json');

  void markState(String path, String state) => states[path] = state;

  /// 写入清单。`dbCommitted` 标记数据库事务是否已经提交。
  Future<void> writeManifest({required bool dbCommitted}) async {
    final manifest = <String, Object?>{
      'operation_id': operationId,
      'created_at': DateTimeUtils.toUtcMs(DateTime.now()),
      'db_committed': dbCommitted,
      'files': <Map<String, Object?>>[
        for (var index = 0; index < files.length; index++)
          <String, Object?>{
            'path': files[index].entry.path,
            'sha256': files[index].entry.sha256,
            'staged': files[index].file.path.split(Platform.pathSeparator).last,
            if (states[files[index].entry.path] != null)
              'state': states[files[index].entry.path],
          },
      ],
    };
    await manifestFile.writeAsString(jsonEncode(manifest), flush: true);
  }

  /// 数据库事务提交后立刻登记，供下次启动判断能否安全续写。
  Future<void> markCommitted() => writeManifest(dbCommitted: true);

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
    this.conflicts = 0,
  });

  final int restored;

  /// 目标已存在且哈希一致：确实不需要再写。
  final int skipped;

  final int failed;

  /// 目标已存在但内容不同（用户原有附件）：保留用户文件，不算跳过成功。
  final int conflicts;
}

/// 单个附件的落位结果。
enum _AttachmentOutcome {
  /// 本次新写入成功。
  restored,

  /// 补齐了上次中断留下的半截副本。
  completedPartial,

  /// 目标已存在且哈希一致，无需再写。
  alreadyPresent,

  /// 目标已被用户文件占用，内容不同，不覆盖。
  conflict,

  /// 读写或校验失败，暂存副本保留。
  failed,
}

/// 暂存清单。
class _StagingManifest {
  const _StagingManifest({
    required this.entries,
    this.operationId,
    this.dbCommitted,
  });

  final List<_ManifestEntry> entries;

  /// 清单所属恢复任务的 ID（V3.4.2 起写入）。
  final String? operationId;

  /// 数据库事务是否已提交（V3.4.2 起写入；旧版本清单为 `null`）。
  final bool? dbCommitted;
}

/// 暂存清单条目：正式相对路径 + 内容摘要 + 暂存文件名。
class _ManifestEntry {
  const _ManifestEntry({
    required this.path,
    required this.sha256,
    required this.stagedName,
  });

  final String path;
  final String sha256;
  final String stagedName;
}

/// 中断附件恢复的结果。
class BackupAttachmentRecovery {
  const BackupAttachmentRecovery({
    this.restored = 0,
    this.skipped = 0,
    this.failed = 0,
    this.conflicts = 0,
    this.discarded = 0,
  });

  /// 本次补写成功的附件数。
  final int restored;

  /// 目标已存在且哈希一致、确实无需写入的附件数。
  final int skipped;

  /// 仍失败的附件数（暂存目录保留，下次启动继续尝试）。
  final int failed;

  /// 目标被用户文件占用而保留原文件的附件数。
  ///
  /// 不计入 [skipped]：备份内容并没有落位，属于需要告知用户的情况。
  final int conflicts;

  /// 因缺少清单或数据库未提交而清理的残留目录数。
  final int discarded;

  bool get hasWork =>
      restored > 0 || failed > 0 || conflicts > 0 || discarded > 0;

  bool get isComplete => failed == 0;
}
