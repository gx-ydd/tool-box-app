import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/base32.dart';
import '../../data/models/mfa_category.dart';

/// 从 `otpauth://` 链接解析出的参数（仅内存使用，禁止持久化）。
class OtpAuthData {
  const OtpAuthData({
    required this.issuer,
    required this.accountName,
    required this.secret,
    this.algorithm = MfaAlgorithm.sha1,
    this.digits = 6,
    this.periodSeconds = 30,
  });

  final String issuer;
  final String accountName;

  /// Base32 密钥，仅在录入流程内短暂持有。
  final String secret;

  final MfaAlgorithm algorithm;
  final int digits;
  final int periodSeconds;

  String get displayName {
    final service = issuer.trim();
    if (service.isEmpty) return accountName;
    return '$service · $accountName';
  }
}

/// `otpauth://` 解析器。
///
/// 只支持标准 TOTP；以下情况必须明确报错，不能按普通 TOTP 错误解析：
/// - Google Authenticator 迁移二维码（`otpauth-migration://`）；
/// - HOTP（计数器型）验证码；
/// - 缺少 secret 或 secret 非法；
/// - 厂商私有的推送/扫码登录协议。
class MfaUriParser {
  MfaUriParser._();

  static const String _scheme = 'otpauth';

  /// 判断文本是否像 otpauth 链接。
  static bool looksLikeOtpUri(String raw) {
    final lower = raw.trim().toLowerCase();
    return lower.startsWith('otpauth://') ||
        lower.startsWith('otpauth-migration://');
  }

  static OtpAuthData parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      throw const AppException(AppErrorType.validation, '链接内容为空');
    }
    final lower = text.toLowerCase();
    if (lower.startsWith('otpauth-migration://') ||
        lower.contains('otpauth-migration')) {
      throw const AppException(
        AppErrorType.validation,
        '这是验证器迁移二维码，本应用不支持该协议。请在原 App 中逐个查看并手动录入密钥，或导出标准 otpauth 链接。',
      );
    }
    if (!lower.startsWith('$_scheme://')) {
      throw const AppException(
        AppErrorType.validation,
        '不是有效的 otpauth 链接，应以 otpauth://totp/ 开头',
      );
    }

    final uri = Uri.tryParse(text);
    if (uri == null) {
      throw const AppException(AppErrorType.validation, '链接格式无法解析');
    }
    if (uri.host.toLowerCase() != 'totp') {
      if (uri.host.toLowerCase() == 'hotp') {
        throw const AppException(
          AppErrorType.validation,
          '暂不支持 HOTP（计数器型）验证码，仅支持标准 TOTP',
        );
      }
      throw AppException(
        AppErrorType.validation,
        '不支持的验证码类型：${uri.host}，仅支持 totp',
      );
    }

    final secret = uri.queryParameters['secret']?.replaceAll(' ', '') ?? '';
    if (secret.isEmpty) {
      throw const AppException(AppErrorType.validation, '链接中缺少 secret 参数');
    }
    if (!Base32.isValid(secret)) {
      throw const AppException(
        AppErrorType.validation,
        'secret 不是合法的 Base32 密钥',
      );
    }

    // label 形如 /Issuer:account 或 /account，需要按 URI 规则解码。
    final label = _decodeLabel(uri.path);
    var issuer = (uri.queryParameters['issuer'] ?? '').trim();
    var accountName = label;

    if (label.contains(':')) {
      final index = label.indexOf(':');
      final labelIssuer = label.substring(0, index).trim();
      accountName = label.substring(index + 1).trim();
      if (issuer.isEmpty) issuer = labelIssuer;
    }
    if (accountName.isEmpty) {
      throw const AppException(AppErrorType.validation, '链接中缺少账号名称');
    }

    final digits = _parseInt(uri.queryParameters['digits'], 6);
    if (digits != 6 && digits != 8) {
      throw AppException(
        AppErrorType.validation,
        '不支持的验证码位数：$digits（仅支持 6 或 8）',
      );
    }
    final period = _parseInt(uri.queryParameters['period'], 30);
    if (period < 10 || period > 600) {
      throw AppException(
        AppErrorType.validation,
        '不支持的验证码周期：$period 秒（支持 10 ~ 600）',
      );
    }
    final algorithmText = (uri.queryParameters['algorithm'] ?? 'SHA1')
        .toUpperCase();
    if (!const <String>['SHA1', 'SHA256', 'SHA512'].contains(algorithmText)) {
      throw AppException(
        AppErrorType.validation,
        '不支持的哈希算法：$algorithmText（仅支持 SHA1 / SHA256 / SHA512）',
      );
    }

    return OtpAuthData(
      issuer: issuer,
      accountName: accountName,
      secret: secret.toUpperCase(),
      algorithm: MfaAlgorithm.fromWire(algorithmText),
      digits: digits,
      periodSeconds: period,
    );
  }

  static String _decodeLabel(String path) {
    var value = path;
    while (value.startsWith('/')) {
      value = value.substring(1);
    }
    try {
      return Uri.decodeComponent(value).trim();
    } on Object {
      return value.trim();
    }
  }

  static int _parseInt(String? raw, int fallback) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    return int.tryParse(raw.trim()) ?? fallback;
  }
}
