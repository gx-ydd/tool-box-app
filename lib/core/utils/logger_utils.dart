import 'package:logger/logger.dart';

import '../exceptions/app_exception.dart';
import '../security/ai_outbound_guard.dart';

/// 统一日志输出。
///
/// 约定：
/// - 所有网络请求与 AI 交互日志都必须脱敏后再输出；
/// - 脱敏统一走 [AiOutboundGuard]，覆盖 MFA 密钥、otpauth 链接、动态验证码、
///   API Key、Authorization 头、JWT、私钥与备份密码；
/// - Release 包不输出 Debug/Info 日志，但 **保留** Warning/Error：
///   完全静默会掩盖故障，让线上问题无法定位；
/// - 日志不得包含完整原始异常对象（异常文本可能内嵌用户数据）。
class LoggerUtils {
  LoggerUtils._();

  static final Logger _logger = Logger(
    printer: PrettyPrinter(
      methodCount: 2,
      errorMethodCount: 8,
      lineLength: 100,
      colors: false,
      printEmojis: false,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
  );

  static bool _enabled = true;

  /// 测试注入的输出接收器；为 null 时输出到控制台。
  static void Function(String line)? _sink;

  /// 在 `main` 中根据构建模式关闭调试日志。
  static void configure({required bool enableVerbose}) {
    _enabled = enableVerbose;
  }

  /// 仅测试使用：捕获日志文本，避免直接读控制台。
  static void setSinkForTest(void Function(String line)? sink) {
    _sink = sink;
  }

  static void d(String message, {Object? error, StackTrace? stackTrace}) {
    if (!_enabled) return;
    _emit('D', message, error, stackTrace);
  }

  static void i(String message, {Object? error, StackTrace? stackTrace}) {
    if (!_enabled) return;
    _emit('I', message, error, stackTrace);
  }

  static void w(String message, {Object? error, StackTrace? stackTrace}) {
    // Release 也保留警告：否则线上故障无法定位。
    _emit('W', message, error, stackTrace);
  }

  static void e(String message, {Object? error, StackTrace? stackTrace}) {
    _emit('E', message, error, stackTrace);
  }

  static void _emit(
    String level,
    String message,
    Object? error,
    StackTrace? stackTrace,
  ) {
    final safeMessage = sanitizeForLog(message);
    final safeError = error == null ? null : describeError(error);
    final sink = _sink;
    if (sink != null) {
      final buffer = StringBuffer('[$level] $safeMessage');
      if (safeError != null) buffer.write(' | $safeError');
      sink(buffer.toString());
      return;
    }
    switch (level) {
      case 'D':
        _logger.d(safeMessage, error: safeError, stackTrace: stackTrace);
      case 'I':
        _logger.i(safeMessage, error: safeError, stackTrace: stackTrace);
      case 'W':
        _logger.w(safeMessage, error: safeError, stackTrace: stackTrace);
      default:
        _logger.e(safeMessage, error: safeError, stackTrace: stackTrace);
    }
  }

  /// 日志文本脱敏：供内部与测试使用。
  static String sanitizeForLog(String message) {
    final sanitized = AiOutboundGuard.inspect(
      message,
      origin: AiOutboundOrigin.businessData,
    ).text;
    return sanitized.length > 4000
        ? '${sanitized.substring(0, 4000)}…'
        : sanitized;
  }

  /// 异常文本脱敏：只保留业务可读信息与脱敏后的 detail。
  static String describeError(Object error) {
    final String raw;
    if (error is AppException) {
      final detail = error.detail == null ? '' : ' | ${error.detail}';
      raw = 'AppException(${error.type.name}): ${error.message}$detail';
    } else {
      raw = '$error';
    }
    final redacted = sanitizeForLog(raw);
    return redacted.length > 1200
        ? '${redacted.substring(0, 1200)}…'
        : redacted;
  }

  /// 对密钥类字符串脱敏，仅保留首尾少量字符。
  static String maskSecret(String? value) {
    if (value == null || value.isEmpty) return 'null';
    if (value.length <= 8) return '***(len=${value.length})';
    final head = value.substring(0, 4);
    final tail = value.substring(value.length - 4);
    return '$head***$tail(len=${value.length})';
  }

  /// 将任意字符串中的敏感凭证替换为掩码，用于日志兜底。
  static String redact(String input) => sanitizeForLog(input);
}
