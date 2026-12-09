import 'dart:convert';

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/app_error_messages.dart';
import '../../../../core/services/secure_storage_service.dart';
import '../../../../core/utils/logger_utils.dart';
import 'mfa_lock_service.dart';

/// MFA 密钥存储。
///
/// 安全约定：
/// - 密钥只写入平台安全存储（Keychain / Keystore），不进入 SQLite；
/// - 读取必须存在有效的解锁会话，UI 状态不能绕过；
/// - 任何路径都不记录密钥内容到日志。
///
/// 键名机制（V3.3.1）：
/// - `mfa_accounts.secret_ref` 是唯一事实来源，读取一律按引用寻址；
/// - 历史账号的引用就是 [legacyKeyOf]，格式 `mfa.secret.v1.{accountId}`，
///   与 V3.3.0 完全一致，升级后可直接读取，无需迁移；
/// - 更换密钥时写入新的轮换引用 `mfa.secret.v1.{accountId}.r{时间戳}`，
///   提交元数据后再清理旧引用，避免「新密钥 + 旧算法参数」的中间态。
class MfaSecretStore {
  MfaSecretStore({
    required SecureStorageService secureStorage,
    required MfaLockService lockService,
  }) : _secureStorage = secureStorage,
       _lockService = lockService;

  final SecureStorageService _secureStorage;
  final MfaLockService _lockService;

  /// 安全存储 Key 使用独立命名空间（历史格式，勿修改）。
  static String keyOf(String accountId) => legacyKeyOf(accountId);

  /// 历史键名格式：`mfa.secret.v1.{accountId}`。
  static String legacyKeyOf(String accountId) => 'mfa.secret.v1.$accountId';

  /// 更换密钥期间的临时引用（未提交）。
  static String pendingKeyOf(String accountId) =>
      '${legacyKeyOf(accountId)}.pending';

  /// 轮换后的新引用。
  ///
  /// [operationId] 会追加到时间戳之后（V3.4.2）：毫秒时间戳在快速连续替换时
  /// 可能重复，若两次轮换落到同一个引用，第二次写入会覆盖第一次的密钥，
  /// 轮换日志里的「上一引用」也会失去意义。
  static String rotatedKeyOf(
    String accountId,
    DateTime at, {
    String? operationId,
  }) {
    final suffix = operationId == null || operationId.isEmpty
        ? ''
        : '.$operationId';
    return '${legacyKeyOf(accountId)}.r${at.millisecondsSinceEpoch}$suffix';
  }

  /// 轮换日志键：记录「上一个密钥引用 + 与之匹配的算法参数」。
  ///
  /// 只写引用与参数，**绝不包含密钥内容**，因此不扩大明文密钥的访问范围；
  /// 仍处于既有 `mfa.*` 命名空间内，不新增存储命名空间。
  static String rotationJournalKeyOf(String accountId) =>
      'mfa.rotation.v1.$accountId';

  /// 解析引用；空引用回退到历史格式，兼容极端脏数据。
  static String resolveRef(String accountId, String? secretRef) {
    final ref = secretRef?.trim() ?? '';
    return ref.isEmpty ? legacyKeyOf(accountId) : ref;
  }

  /// 按引用写入密钥；失败时抛出 [AppException]，由调用方执行补偿清理。
  Future<void> writeRef(String secretRef, String secret) async {
    await _secureStorage.write(secretRef, secret);
  }

  /// 按引用读取密钥；无有效解锁会话时拒绝。
  ///
  /// 安全约定（V3.3.1 加固）：
  /// - `await` 前后都校验会话：读取期间被锁定/后台切换时结果作废；
  /// - **不续期**解锁会话。验证码每秒刷新、列表重新加载都会读取密钥，
  ///   若在读取时就续期，解锁会话将永远不会过期。
  ///   续期只能由 [`MfaLockService.touch`] 在真实用户操作时显式触发。
  Future<String> readRef(String secretRef) async {
    if (!_lockService.ensureUnlocked()) {
      throw const AppException(
        AppErrorType.unauthorized,
        '验证器已锁定，请先验证身份',
        code: AppErrorMessages.mfaLocked,
      );
    }
    final generation = _lockService.sessionGeneration;
    final value = await _secureStorage.read(secretRef);
    if (!_lockService.isUnlocked ||
        generation != _lockService.sessionGeneration) {
      throw const AppException(
        AppErrorType.unauthorized,
        '验证器已锁定，请先验证身份',
        code: AppErrorMessages.mfaLocked,
      );
    }
    if (value == null || value.isEmpty) {
      throw const AppException(
        AppErrorType.unknown,
        '本地密钥缺失，该账号无法生成验证码，请重新录入或从加密备份恢复',
        code: AppErrorMessages.mfaSecretMissing,
      );
    }
    return value;
  }

  /// 按引用仅检查密钥是否存在，不读取内容、不要求解锁。
  Future<bool> existsRef(String secretRef) async {
    try {
      final value = await _secureStorage.read(secretRef);
      return value != null && value.isNotEmpty;
    } on Object catch (error) {
      LoggerUtils.w('检查 MFA 密钥失败：$error');
      return false;
    }
  }

  /// 按引用删除密钥。
  Future<void> deleteRef(String secretRef) async {
    await _secureStorage.delete(secretRef);
  }

  // --------------------------------------------------- 轮换日志（不含密钥）

  /// 写入轮换日志；失败只记录，不阻断轮换主流程。
  ///
  /// 日志内容：`previous_ref` 与当时生效的 `algorithm` / `digits` /
  /// `period_seconds`。作用是在轮换引用丢失时，能够**成套**恢复旧密钥与
  /// 旧参数，而不是把旧密钥配上新参数（验证码会永久错误）。
  Future<void> writeRotationJournal(
    String accountId,
    Map<String, Object?> journal,
  ) async {
    try {
      await _secureStorage.write(
        rotationJournalKeyOf(accountId),
        jsonEncode(journal),
      );
    } on Object catch (error) {
      LoggerUtils.w('写入 MFA 轮换日志失败：$error');
    }
  }

  /// 读取轮换日志；不存在或格式损坏时返回 `null`。
  Future<Map<String, Object?>?> readRotationJournal(String accountId) async {
    try {
      final raw = await _secureStorage.read(rotationJournalKeyOf(accountId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, Object?>();
      return null;
    } on Object catch (error) {
      LoggerUtils.w('读取 MFA 轮换日志失败：$error');
      return null;
    }
  }

  /// 删除轮换日志（轮换提交并清理完成后调用）。
  Future<void> deleteRotationJournal(String accountId) async {
    try {
      await _secureStorage.delete(rotationJournalKeyOf(accountId));
    } on Object catch (error) {
      LoggerUtils.w('清理 MFA 轮换日志失败：$error');
    }
  }

  // ------------------------------------------------------- 兼容旧调用点

  /// 按账号 ID 写入历史格式键（新增账号使用）。
  Future<void> write(String accountId, String secret) =>
      writeRef(legacyKeyOf(accountId), secret);

  /// 按账号 ID 读取历史格式键（仅供旧路径使用）。
  Future<String> read(String accountId) => readRef(legacyKeyOf(accountId));

  Future<bool> exists(String accountId) => existsRef(legacyKeyOf(accountId));

  Future<void> delete(String accountId) => deleteRef(legacyKeyOf(accountId));
}
