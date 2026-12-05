import 'package:local_auth/local_auth.dart';

import '../utils/logger_utils.dart';

/// 本地身份验证可用性。
enum LocalAuthAvailability {
  /// 可使用生物识别或设备凭证。
  available,

  /// 设备无生物识别硬件。
  noHardware,

  /// 有硬件但未录入指纹/面容。
  notEnrolled,

  /// 当前平台不支持或插件不可用。
  unsupported,
}

/// 本地身份验证结果。
enum LocalAuthOutcome { success, failed, cancelled, unavailable, lockedOut }

class LocalAuthResult {
  const LocalAuthResult(this.outcome, {this.message});

  final LocalAuthOutcome outcome;
  final String? message;

  bool get isSuccess => outcome == LocalAuthOutcome.success;
}

/// 本地身份验证抽象，便于测试注入。
abstract class LocalAuthenticator {
  Future<LocalAuthAvailability> availability();

  Future<LocalAuthResult> authenticate({required String reason});
}

/// 基于 `local_auth` 的实现。
///
/// 说明：生物识别弹窗只代表「本机用户在场」，并不等于密钥已获得硬件级隔离保护。
/// 密钥的实际保护强度由平台安全存储（Keystore / Keychain）决定。
class BiometricService implements LocalAuthenticator {
  BiometricService({LocalAuthentication? authentication})
    : _auth = authentication ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<LocalAuthAvailability> availability() async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return LocalAuthAvailability.unsupported;
      final canCheck = await _auth.canCheckBiometrics;
      final enrolled = await _auth.getAvailableBiometrics();
      if (!canCheck && enrolled.isEmpty) {
        // 部分设备仅支持 PIN/图案等设备凭证，仍视为可用。
        return LocalAuthAvailability.available;
      }
      if (enrolled.isEmpty) return LocalAuthAvailability.notEnrolled;
      return LocalAuthAvailability.available;
    } on Object catch (error) {
      LoggerUtils.w('检测本地身份验证能力失败：$error');
      return LocalAuthAvailability.unsupported;
    }
  }

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        // 切到后台再回来时继续本次验证，避免系统弹窗被中断。
        persistAcrossBackgrounding: true,
      );
      return LocalAuthResult(
        ok ? LocalAuthOutcome.success : LocalAuthOutcome.cancelled,
      );
    } on Object catch (error) {
      final text = error.toString();
      LoggerUtils.w('本地身份验证失败：$text');
      if (text.contains('LockedOut') || text.contains('lockout')) {
        return const LocalAuthResult(
          LocalAuthOutcome.lockedOut,
          message: '尝试次数过多，请稍后再试或使用设备密码解锁',
        );
      }
      if (text.contains('NotAvailable') ||
          text.contains('not available') ||
          text.contains('MissingPlugin')) {
        return const LocalAuthResult(
          LocalAuthOutcome.unavailable,
          message: '当前设备不支持本地身份验证',
        );
      }
      // Android 侧 `uiUnavailable` 的典型原因是宿主 Activity 不是
      // FragmentActivity（BiometricPrompt 的硬性要求），或系统锁屏未设置。
      // 这类问题属于环境配置，不能笼统地提示「验证未通过」。
      if (text.contains('uiUnavailable') || text.contains('FragmentActivity')) {
        return const LocalAuthResult(
          LocalAuthOutcome.unavailable,
          message: '系统身份验证界面不可用，请确认已设置锁屏密码或指纹',
        );
      }
      return const LocalAuthResult(LocalAuthOutcome.failed, message: '身份验证未通过');
    }
  }
}
