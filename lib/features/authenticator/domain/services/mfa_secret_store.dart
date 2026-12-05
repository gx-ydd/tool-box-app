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
class MfaSecretStore {
  MfaSecretStore({
    required SecureStorageService secureStorage,
    required MfaLockService lockService,
  }) : _secureStorage = secureStorage,
       _lockService = lockService;

  final SecureStorageService _secureStorage;
  final MfaLockService _lockService;

  /// 安全存储 Key 使用独立命名空间。
  static String keyOf(String accountId) => 'mfa.secret.v1.$accountId';

  /// 写入密钥；失败时抛出 [AppException]，由调用方执行补偿清理。
  Future<void> write(String accountId, String secret) async {
    await _secureStorage.write(keyOf(accountId), secret);
  }

  /// 读取密钥；无有效解锁会话时拒绝。
  Future<String> read(String accountId) async {
    if (!_lockService.ensureUnlocked()) {
      throw const AppException(AppErrorType.unauthorized, '验证器已锁定，请先验证身份');
    }
    final value = await _secureStorage.read(keyOf(accountId));
    if (value == null || value.isEmpty) {
      throw const AppException(
        AppErrorType.unknown,
        '本地密钥缺失，该账号无法生成验证码，请重新录入或从加密备份恢复',
      );
    }
    _lockService.touch();
    return value;
  }

  /// 仅检查密钥是否存在，不读取内容、不要求解锁。
  Future<bool> exists(String accountId) async {
    try {
      final value = await _secureStorage.read(keyOf(accountId));
      return value != null && value.isNotEmpty;
    } on Object catch (error) {
      LoggerUtils.w('检查 MFA 密钥失败：$error');
      return false;
    }
  }

  Future<void> delete(String accountId) async {
    await _secureStorage.delete(keyOf(accountId));
  }
}
