import 'dart:convert';

import '../../../core/constants/app_constants.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/utils/id_utils.dart';

/// JSON 处理结果。
class JsonToolResult {
  const JsonToolResult({required this.output, this.byteLength = 0});

  final String output;
  final int byteLength;
}

/// Base64 处理结果。
class Base64ToolResult {
  const Base64ToolResult({required this.output, required this.bytes});

  final String output;
  final List<int> bytes;
}

/// 开发工具集：JSON、Base64、URL、UUID 与时间戳。
///
/// 所有方法都是纯函数，不使用网络、不写数据库；
/// 输入长度受限，避免超大文本阻塞 UI。
class DevTextTools {
  DevTextTools._();

  // ------------------------------------------------------------ JSON

  static JsonToolResult formatJson(String input, {int indent = 2}) {
    final trimmed = _checkJsonInput(input);
    final width = indent.clamp(1, 8);
    try {
      final decoded = jsonDecode(trimmed);
      final output = JsonEncoder.withIndent(' ' * width).convert(decoded);
      return JsonToolResult(
        output: output,
        byteLength: utf8.encode(output).length,
      );
    } on FormatException catch (error) {
      throw AppException(
        AppErrorType.validation,
        _describeJsonError(trimmed, error),
      );
    }
  }

  static JsonToolResult minifyJson(String input) {
    final trimmed = _checkJsonInput(input);
    try {
      final decoded = jsonDecode(trimmed);
      final output = jsonEncode(decoded);
      return JsonToolResult(
        output: output,
        byteLength: utf8.encode(output).length,
      );
    } on FormatException catch (error) {
      throw AppException(
        AppErrorType.validation,
        _describeJsonError(trimmed, error),
      );
    }
  }

  /// 校验 JSON 合法性；返回错误提示，合法时返回 `null`。
  static String? validateJson(String input) {
    if (input.trim().isEmpty) return '请输入 JSON 内容';
    try {
      jsonDecode(input.trim());
      return null;
    } on FormatException catch (error) {
      return _describeJsonError(input.trim(), error);
    }
  }

  static String _checkJsonInput(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入 JSON 内容');
    }
    if (trimmed.length > AppConstants.maxJsonToolLength) {
      throw const AppException(AppErrorType.validation, 'JSON 内容过长，已拒绝处理');
    }
    return trimmed;
  }

  static String _describeJsonError(String input, FormatException error) {
    final offset = error.offset;
    if (offset == null || offset < 0 || offset > input.length) {
      return 'JSON 格式不合法：${error.message}';
    }
    var line = 1;
    var column = 1;
    for (var i = 0; i < offset && i < input.length; i++) {
      if (input.codeUnitAt(i) == 0x0A) {
        line++;
        column = 1;
      } else {
        column++;
      }
    }
    return 'JSON 格式不合法：${error.message}（第 $line 行第 $column 列）';
  }

  // ------------------------------------------------------------ Base64

  static String base64EncodeText(String input, {bool urlSafe = false}) {
    final bytes = utf8.encode(input);
    if (urlSafe) {
      return base64UrlEncode(bytes).replaceAll('=', '');
    }
    return base64Encode(bytes);
  }

  static Base64ToolResult base64DecodeText(
    String input, {
    bool urlSafe = false,
  }) {
    final cleaned = input.replaceAll(RegExp(r'\s'), '');
    if (cleaned.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入需要解码的内容');
    }
    try {
      final normalized = _padBase64(
        urlSafe ? cleaned.replaceAll('-', '+').replaceAll('_', '/') : cleaned,
      );
      final bytes = base64Decode(normalized);
      final text = utf8.decode(bytes, allowMalformed: true);
      return Base64ToolResult(output: text, bytes: bytes);
    } on FormatException {
      throw const AppException(
        AppErrorType.validation,
        '内容不是合法的 Base64 / Base64URL',
      );
    }
  }

  static String _padBase64(String value) {
    final remainder = value.length % 4;
    if (remainder == 0) return value;
    return value + '=' * (4 - remainder);
  }

  // ------------------------------------------------------------ URL

  /// 组件模式：对整个输入做百分号编码（适合参数值）。
  static String urlEncodeComponent(String input) {
    if (input.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入需要编码的内容');
    }
    return Uri.encodeComponent(input);
  }

  static String urlDecodeComponent(String input) {
    try {
      return Uri.decodeComponent(input);
    } on ArgumentError {
      throw const AppException(AppErrorType.validation, 'URL 编码不合法，存在无效的百分号转义');
    }
  }

  /// 完整 URL 模式：仅编码非法字符，保留 `:/?#[]@` 等结构字符。
  static String urlEncodeFull(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入需要编码的 URL');
    }
    return Uri.encodeFull(trimmed);
  }

  static String urlDecodeFull(String input) {
    try {
      return Uri.decodeFull(input);
    } on ArgumentError {
      throw const AppException(AppErrorType.validation, 'URL 编码不合法，存在无效的百分号转义');
    }
  }

  // ------------------------------------------------------------ UUID

  static String uuidV4() => IdUtils.next();

  static List<String> uuidBatch(int count) {
    if (count < 1 || count > AppConstants.maxBatchGenerateCount) {
      throw AppException(
        AppErrorType.validation,
        '单次可生成 1 ~ ${AppConstants.maxBatchGenerateCount} 个 UUID',
      );
    }
    return List<String>.generate(count, (_) => IdUtils.next());
  }

  static bool isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value.trim());

  // ------------------------------------------------------------ 时间戳

  /// 秒级/毫秒级时间戳自动识别（10 位及以下按秒，其余按毫秒）。
  static DateTime parseTimestamp(String input) {
    final text = input.trim();
    final value = int.tryParse(text);
    if (value == null) {
      throw const AppException(AppErrorType.validation, '时间戳必须是整数');
    }
    if (value < 0) {
      throw const AppException(AppErrorType.validation, '暂不支持负数时间戳');
    }
    if (text.length <= 10) {
      return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  static int toSeconds(DateTime value) =>
      value.toUtc().millisecondsSinceEpoch ~/ 1000;

  static int toMilliseconds(DateTime value) =>
      value.toUtc().millisecondsSinceEpoch;
}
