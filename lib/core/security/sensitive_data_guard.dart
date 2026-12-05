import '../../app/router/route_path.dart';

/// 敏感数据防护：敏感页面识别与脱敏工具。
///
/// 安全边界不能只依赖 AI System Prompt：
/// - 敏感页面隐藏 AI 悬浮入口，也不采集页面上下文；
/// - 发往 AI 的文本必须显式经过此处脱敏；
/// - MFA 密钥、动态验证码、备份密码永远不会进入 AI 请求。
class SensitiveDataGuard {
  SensitiveDataGuard._();

  /// 必须隐藏 AI 悬浮入口的路径前缀。
  static const List<String> sensitivePathPrefixes = <String>[
    RoutePath.mfa,
    RoutePath.mfaAdd,
    RoutePath.mfaBackup,
    RoutePath.passwordGenerator,
    RoutePath.qrTool,
    RoutePath.jwtTool,
    RoutePath.aiSettings,
  ];

  /// 判断当前路由是否属于敏感页面。
  static bool isSensitiveLocation(String location) {
    for (final prefix in sensitivePathPrefixes) {
      if (location == prefix || location.startsWith('$prefix/')) return true;
    }
    return false;
  }

  /// 判断文本中是否可能包含 MFA 凭据（otpauth URI 或 Base32 密钥）。
  static bool containsOtpCredential(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('otpauth://')) return true;
    if (lower.contains('secret=') && lower.contains('totp')) return true;
    return false;
  }

  /// 从任意文本中移除 otpauth URI，避免误发给 AI。
  static String stripOtpCredentials(String text) {
    return text
        .replaceAll(
          RegExp(r'otpauth://[^\s]+', caseSensitive: false),
          '[已屏蔽的验证器链接]',
        )
        .replaceAll(
          RegExp(r'secret\s*=\s*[A-Z2-7]{8,}', caseSensitive: false),
          'secret=[已屏蔽]',
        );
  }

  /// 遮蔽动态验证码（仅保留首尾各 2 位）。
  static String maskCode(String code) {
    if (code.length <= 4) return '••••';
    return '${code.substring(0, 2)}${'•' * (code.length - 4)}'
        '${code.substring(code.length - 2)}';
  }

  /// 遮蔽密钥：只显示长度与末 4 位。
  static String maskSecret(String secret) {
    if (secret.length <= 4) return '••••';
    return '••••••${secret.substring(secret.length - 4)}';
  }

  /// 对 URL 中的认证参数脱敏（token / key / secret / password / sig 等）。
  static String redactUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return raw;
    if (uri.queryParameters.isEmpty) return raw;
    const sensitiveKeys = <String>{
      'token',
      'access_token',
      'api_key',
      'apikey',
      'key',
      'secret',
      'password',
      'passwd',
      'pwd',
      'sig',
      'signature',
      'authorization',
      'auth',
      'session',
      'code',
    };
    final redacted = <String, String>{};
    uri.queryParameters.forEach((key, value) {
      redacted[key] = sensitiveKeys.contains(key.toLowerCase()) ? '***' : value;
    });
    return uri.replace(queryParameters: redacted).toString();
  }

  /// 脱敏 HTTP 请求头：只保留键名，敏感值替换为 `***`。
  static Map<String, String> redactHeaders(Map<String, String> headers) {
    const sensitiveKeys = <String>{
      'authorization',
      'cookie',
      'set-cookie',
      'proxy-authorization',
      'x-api-key',
      'x-auth-token',
    };
    return headers.map(
      (key, value) => MapEntry(
        key,
        sensitiveKeys.contains(key.toLowerCase()) ? '***' : value,
      ),
    );
  }
}
