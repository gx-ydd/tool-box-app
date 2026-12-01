import 'package:logger/logger.dart';

/// 统一日志输出。
///
/// 约定：
/// - 所有网络请求与 AI 交互日志必须先调用 [maskSecret] 脱敏。
/// - Release 包不输出 Debug/Info 级别日志，避免敏感数据残留。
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

  /// 在 `main` 中根据构建模式关闭调试日志。
  static void configure({required bool enableVerbose}) {
    _enabled = enableVerbose;
  }

  static void d(String message, {Object? error, StackTrace? stackTrace}) {
    if (!_enabled) return;
    _logger.d(message, error: error, stackTrace: stackTrace);
  }

  static void i(String message, {Object? error, StackTrace? stackTrace}) {
    if (!_enabled) return;
    _logger.i(message, error: error, stackTrace: stackTrace);
  }

  static void w(String message, {Object? error, StackTrace? stackTrace}) {
    _logger.w(message, error: error, stackTrace: stackTrace);
  }

  static void e(String message, {Object? error, StackTrace? stackTrace}) {
    _logger.e(message, error: error, stackTrace: stackTrace);
  }

  /// 对密钥类字符串脱敏，仅保留首尾少量字符。
  static String maskSecret(String? value) {
    if (value == null || value.isEmpty) return 'null';
    if (value.length <= 8) return '***(len=${value.length})';
    final head = value.substring(0, 4);
    final tail = value.substring(value.length - 4);
    return '$head***$tail(len=${value.length})';
  }

  /// 将任意字符串中的 sk-xxx 形式密钥替换为掩码，用于日志兜底。
  static String redact(String input) {
    return input.replaceAllMapped(
      RegExp(r'sk-[A-Za-z0-9_\-]{8,}'),
      (match) => maskSecret(match.group(0)),
    );
  }
}
