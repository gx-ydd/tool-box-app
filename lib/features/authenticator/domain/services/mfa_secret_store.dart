import '../../../../core/exceptions/app_exception.dart';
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
  static String rotatedKeyOf(String accountId, DateTime at) =>
      '${legacyKeyOf(accountId)}.r${at.millisecondsSinceEpoch}';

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
      throw const AppException(AppErrorType.unauthorized, '验证器已锁定，请先验证身份');
    }
    final generation = _lockService.sessionGeneration;
    final value = await _secureStorage.read(secretRef);
    if (!_lockService.isUnlocked ||
        generation != _lockService.sessionGeneration) {
      throw const AppException(AppErrorType.unauthorized, '验证器已锁定，请先验证身份');
    }
    if (value == null || value.isEmpty) {
      throw const AppException(
        AppErrorType.unknown,
        '本地密钥缺失，该账号无法生成验证码，请重新录入或从加密备份恢复',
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

  // ------------------------------------------------------- 兼容旧调用点

  /// 按账号 ID 写入历史格式键（新增账号使用）。
  Future<void> write(String accountId, String secret) =>
      writeRef(legacyKeyOf(accountId), secret);

  /// 按账号 ID 读取历史格式键（仅供旧路径使用）。
  Future<String> read(String accountId) => readRef(legacyKeyOf(accountId));

  Future<bool> exists(String accountId) => existsRef(legacyKeyOf(accountId));

  Future<void> delete(String accountId) => deleteRef(legacyKeyOf(accountId));
}
