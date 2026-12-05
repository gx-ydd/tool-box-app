import 'dart:typed_data';

/// RFC 4648 Base32 编解码。
///
/// 仅用于 TOTP 密钥（`otpauth://` 中的 `secret` 参数）。
/// 解码时忽略空格、连字符与填充符，大小写不敏感。
class Base32 {
  Base32._();

  static const String _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  /// Base32 编码，默认补 `=` 到 8 的整数倍。
  static String encode(List<int> bytes, {bool padding = false}) {
    if (bytes.isEmpty) return '';
    final buffer = StringBuffer();
    var bits = 0;
    var value = 0;
    for (final byte in bytes) {
      value = (value << 8) | (byte & 0xFF);
      bits += 8;
      while (bits >= 5) {
        buffer.write(_alphabet[(value >> (bits - 5)) & 0x1F]);
        bits -= 5;
      }
    }
    if (bits > 0) {
      buffer.write(_alphabet[(value << (5 - bits)) & 0x1F]);
    }
    final encoded = buffer.toString();
    if (!padding) return encoded;
    final remainder = encoded.length % 8;
    if (remainder == 0) return encoded;
    return encoded + '=' * (8 - remainder);
  }

  /// Base32 解码。
  ///
  /// 非法字符会抛出 [FormatException]，由调用方转换为用户可读提示。
  static Uint8List decode(String input) {
    final normalized = input
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-=]'), '')
        .trim();
    if (normalized.isEmpty) return Uint8List(0);

    final output = <int>[];
    var bits = 0;
    var value = 0;
    for (final codeUnit in normalized.codeUnits) {
      final index = _alphabet.indexOf(String.fromCharCode(codeUnit));
      if (index < 0) {
        throw FormatException(
          'Base32 密钥包含非法字符：${String.fromCharCode(codeUnit)}',
        );
      }
      value = (value << 5) | index;
      bits += 5;
      if (bits >= 8) {
        output.add((value >> (bits - 8)) & 0xFF);
        bits -= 8;
      }
    }
    return Uint8List.fromList(output);
  }

  /// 校验是否为合法 Base32 字符串（去除空白后长度与字符集均合法）。
  static bool isValid(String? input) {
    if (input == null || input.trim().isEmpty) return false;
    try {
      return decode(input).isNotEmpty;
    } on FormatException {
      return false;
    }
  }
}
