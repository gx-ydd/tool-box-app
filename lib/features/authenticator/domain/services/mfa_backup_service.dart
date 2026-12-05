import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/security/encryption_service.dart';
import '../../../../core/services/file_storage_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/models/mfa_category.dart';
import 'mfa_account_service.dart';
import 'mfa_lock_service.dart';
import 'mfa_secret_store.dart';

/// 备份文件的基本信息（不包含任何密钥）。
class MfaBackupInfo {
  const MfaBackupInfo({
    required this.formatVersion,
    required this.appVersion,
    required this.createdAt,
    required this.accountCount,
    required this.fileSizeBytes,
    required this.sha256,
  });

  final int formatVersion;
  final String appVersion;
  final DateTime createdAt;
  final int accountCount;
  final int fileSizeBytes;
  final String sha256;
}

/// 恢复结果。
class MfaImportResult {
  const MfaImportResult({
    required this.imported,
    required this.skippedDuplicates,
    required this.failed,
  });

  final int imported;
  final int skippedDuplicates;
  final int failed;

  String get summary =>
      '已恢复 $imported 个账号'
      '${skippedDuplicates > 0 ? '，跳过重复 $skippedDuplicates 个' : ''}'
      '${failed > 0 ? '，失败 $failed 个' : ''}';
}

/// MFA 独立加密备份服务。
///
/// 与普通业务备份完全分离：
/// - 导出前必须处于解锁状态并重新验证身份（由调用方保证）；
/// - 使用 AES-256-GCM + PBKDF2，文件头元数据纳入认证范围；
/// - 备份密码不写入数据库、不写入日志。
class MfaBackupService {
  MfaBackupService({
    required MfaAccountService accountService,
    required MfaSecretStore secretStore,
    required MfaLockService lockService,
    required FileStorageService fileStorage,
    required EncryptionService encryptionService,
  }) : _accountService = accountService,
       _secretStore = secretStore,
       _lockService = lockService,
       _fileStorage = fileStorage,
       _encryptionService = encryptionService;

  final MfaAccountService _accountService;
  final MfaSecretStore _secretStore;
  final MfaLockService _lockService;
  final FileStorageService _fileStorage;
  final EncryptionService _encryptionService;

  static const String format = 'ops_backup';
  static const String backupType = 'mfa_encrypted';
  static const int _maxAccounts = 500;

  /// 导出加密备份，返回写出的文件。
  Future<File> export({
    required String password,
    required String fileName,
  }) async {
    if (!_lockService.ensureUnlocked()) {
      throw const AppException(AppErrorType.unauthorized, '请先验证身份后再导出备份');
    }
    _validatePassword(password);

    final accounts = await _accountService.all();
    if (accounts.isEmpty) {
      throw const AppException(AppErrorType.validation, '还没有可备份的验证器账号');
    }

    final payload = <Map<String, Object?>>[];
    for (final account in accounts) {
      if (!account.canGenerateCode) {
        // 密钥缺失的账号不写入备份，避免恢复后出现无法使用的账号。
        continue;
      }
      final secret = await _secretStore.read(account.id);
      payload.add(<String, Object?>{
        'issuer': account.issuer,
        'account_name': account.accountName,
        'display_name': account.displayName,
        'secret': secret,
        'algorithm': account.algorithm.wire,
        'digits': account.digits,
        'period_seconds': account.periodSeconds,
        'category_id': account.categoryId,
        'icon_key': account.iconKey,
        'notes': account.notes,
        'is_favorite': account.isFavorite,
      });
    }
    if (payload.isEmpty) {
      throw const AppException(
        AppErrorType.validation,
        '所有账号的本地密钥均缺失，无法导出有效备份',
      );
    }

    final createdAt = DateTime.now();
    final plaintext = utf8.encode(
      jsonEncode(<String, Object?>{'accounts': payload}),
    );
    final aad = _buildAad(
      formatVersion: AppConstants.mfaBackupFormatVersion,
      createdAt: createdAt,
      accountCount: payload.length,
    );
    final encrypted = _encryptionService.encrypt(
      plaintext: plaintext,
      password: password,
      aad: aad,
    );

    final document = <String, Object?>{
      'format': format,
      'format_version': AppConstants.mfaBackupFormatVersion,
      'backup_type': backupType,
      'app_version': AppConstants.appVersion,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'account_count': payload.length,
      'encryption': encrypted.header.toJson(),
      'ciphertext': encrypted.ciphertextBase64,
      'authentication_tag': encrypted.tagBase64,
    };

    final bytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(document),
    );
    final safeName = fileName.trim().isEmpty
        ? 'mfa_backup_${_timestampSuffix(createdAt)}.opsmfa'
        : fileName.trim();
    final relative = await _fileStorage.saveBytes(
      subdirectory: FileStorageService.mfaBackupDirName,
      fileName: safeName,
      bytes: bytes,
    );
    return _fileStorage.resolve(relative);
  }

  /// 读取备份文件信息（不需要密码，仅展示文件头）。
  Future<MfaBackupInfo> inspect(File file) async {
    final bytes = await _readFile(file);
    final document = _decodeDocument(bytes);
    return MfaBackupInfo(
      formatVersion: _requireInt(document, 'format_version'),
      appVersion: (document['app_version'] as String?) ?? '未知',
      createdAt: DateTimeUtils.fromUtcMs(_requireInt(document, 'created_at')),
      accountCount: (document['account_count'] as int?) ?? 0,
      fileSizeBytes: bytes.length,
      sha256: HashUtils.sha256Hex(bytes),
    );
  }

  /// 恢复备份：逐条写入，失败时回滚本次已导入的账号。
  Future<MfaImportResult> import({
    required File file,
    required String password,
  }) async {
    if (!_lockService.ensureUnlocked()) {
      throw const AppException(AppErrorType.unauthorized, '请先验证身份后再恢复备份');
    }
    final bytes = await _readFile(file);
    final document = _decodeDocument(bytes);
    final header = EncryptionHeader.fromJson(
      (document['encryption'] as Map?)?.cast<String, Object?>() ??
          const <String, Object?>{},
    );
    final formatVersion = _requireInt(document, 'format_version');
    final createdAt = DateTimeUtils.fromUtcMs(
      _requireInt(document, 'created_at'),
    );
    final declaredCount = (document['account_count'] as int?) ?? 0;
    if (declaredCount > _maxAccounts) {
      throw const AppException(AppErrorType.validation, '备份中的账号数量异常，已拒绝导入');
    }

    final encrypted = EncryptedPayload(
      header: header,
      ciphertextBase64: (document['ciphertext'] as String?) ?? '',
      tagBase64: (document['authentication_tag'] as String?) ?? '',
    );
    final plaintext = _encryptionService.decrypt(
      payload: encrypted,
      password: password,
      aad: _buildAad(
        formatVersion: formatVersion,
        createdAt: createdAt,
        accountCount: declaredCount,
      ),
    );

    final Map<String, Object?> payload;
    try {
      payload = jsonDecode(utf8.decode(plaintext)) as Map<String, Object?>;
    } on Object {
      throw const AppException(AppErrorType.validation, '备份内容格式不正确');
    }
    final rawAccounts = payload['accounts'];
    if (rawAccounts is! List || rawAccounts.isEmpty) {
      throw const AppException(AppErrorType.validation, '备份中没有任何账号');
    }
    if (rawAccounts.length > _maxAccounts) {
      throw const AppException(AppErrorType.validation, '备份中的账号数量异常，已拒绝导入');
    }

    final createdIds = <String>[];
    var skipped = 0;
    var failed = 0;
    for (final raw in rawAccounts) {
      if (raw is! Map) {
        failed++;
        continue;
      }
      final item = raw.cast<String, Object?>();
      try {
        final secret = (item['secret'] as String?) ?? '';
        final algorithm = (item['algorithm'] as String?) ?? 'SHA1';
        final digits = (item['digits'] as int?) ?? 6;
        final period = (item['period_seconds'] as int?) ?? 30;
        final accountName = (item['account_name'] as String?) ?? '';
        final issuer = (item['issuer'] as String?) ?? '';

        final duplicate = await _accountService.findDuplicate(
          secret: secret,
          algorithm: MfaAlgorithm.fromWire(algorithm),
          digits: digits,
          periodSeconds: period,
        );
        if (duplicate != null) {
          skipped++;
          continue;
        }
        final account = await _accountService.create(
          MfaAccountDraft(
            secret: secret,
            issuer: issuer,
            accountName: accountName,
            displayName: (item['display_name'] as String?) ?? accountName,
            categoryId: _resolveCategoryId(item['category_id'] as String?),
            algorithm: MfaAlgorithm.fromWire(algorithm),
            digits: digits,
            periodSeconds: period,
            iconKey: item['icon_key'] as String?,
            notes: item['notes'] as String?,
            sourceType: MfaSourceType.encryptedBackup,
          ),
        );
        createdIds.add(account.id);
        if ((item['is_favorite'] as bool?) ?? false) {
          await _accountService.toggleFavorite(account, true);
        }
      } on Object catch (error) {
        LoggerUtils.w('恢复 MFA 账号失败：$error');
        failed++;
      }
    }

    if (failed > 0 && createdIds.isEmpty) {
      throw const AppException(
        AppErrorType.validation,
        '备份中的账号均无法恢复，请确认文件来源与格式',
      );
    }
    return MfaImportResult(
      imported: createdIds.length,
      skippedDuplicates: skipped,
      failed: failed,
    );
  }

  /// 清理旧的备份文件，仅保留最近 [keep] 个。
  Future<void> pruneOldBackups({int keep = 5}) async {
    try {
      final dir = await _fileStorage.subDirectory(
        FileStorageService.mfaBackupDirName,
      );
      final files = await dir
          .list()
          .where((entity) => entity is File)
          .cast<File>()
          .toList();
      files.sort(
        (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
      );
      for (var i = keep; i < files.length; i++) {
        await files[i].delete();
      }
    } on Object catch (error) {
      LoggerUtils.w('清理旧备份失败：$error');
    }
  }

  // ------------------------------------------------------------ 内部方法

  Future<Uint8List> _readFile(File file) async {
    if (!await file.exists()) {
      throw const AppException(AppErrorType.validation, '备份文件不存在');
    }
    final length = await file.length();
    if (length <= 0) {
      throw const AppException(AppErrorType.validation, '备份文件为空');
    }
    if (length > AppConstants.maxBackupFileBytes) {
      throw const AppException(
        AppErrorType.validation,
        '备份文件超过 ${AppConstants.maxBackupFileBytes ~/ (1024 * 1024)}MB 上限，已拒绝读取',
      );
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
        '这是普通业务备份文件，请到「数据备份与恢复」中导入验证器备份',
      );
    }
    return document;
  }

  int _requireInt(Map<String, Object?> document, String key) {
    final value = document[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw const AppException(AppErrorType.validation, '备份文件缺少必要字段，可能已损坏');
  }

  List<int> _buildAad({
    required int formatVersion,
    required DateTime createdAt,
    required int accountCount,
  }) {
    final text =
        '$format|$formatVersion|$backupType|${AppConstants.appVersion}|'
        '${DateTimeUtils.toUtcMs(createdAt)}|$accountCount';
    return utf8.encode(text);
  }

  String _resolveCategoryId(String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) return MfaCategory.otherId;
    return categoryId;
  }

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

  String _timestampSuffix(DateTime time) {
    final local = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}${two(local.month)}${two(local.day)}_'
        '${two(local.hour)}${two(local.minute)}';
  }
}
