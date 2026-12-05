import 'dart:convert';

import '../../../../core/exceptions/app_exception.dart';

/// JWT 解析结果。
///
/// 注意：解码 ≠ 签名验证通过。本工具只做 Base64URL 解码与时间字段解析，
/// 不校验签名、不验证签发方，界面必须明确提示这一点。
class JwtDecoded {
  const JwtDecoded({
    required this.header,
    required this.payload,
    required this.signature,
    this.issuedAt,
    this.expiresAt,
    this.notBefore,
    this.isExpired = false,
    this.isNotYetValid = false,
  });

  final Map<String, dynamic> header;
  final Map<String, dynamic> payload;
  final String signature;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final DateTime? notBefore;
  final bool isExpired;
  final bool isNotYetValid;

  String? get algorithm => header['alg']?.toString();

  String? get subject => payload['sub']?.toString();

  String? get issuer => payload['iss']?.toString();

  List<String> get audience {
    final raw = payload['aud'];
    if (raw is List) return raw.map((item) => '$item').toList(growable: false);
    if (raw == null) return const <String>[];
    return <String>['$raw'];
  }

  /// 结构化展示用的 Header JSON。
  String get headerJson => JsonEncoder.withIndent('  ').convert(header);

  String get payloadJson => JsonEncoder.withIndent('  ').convert(payload);
}

/// JWT 解析器（仅解码，不验证签名）。
class JwtDecoder {
  JwtDecoder._();

  static JwtDecoded decode(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入 JWT');
    }
    final parts = trimmed.split('.');
    if (parts.length != 3) {
      throw AppException(
        AppErrorType.validation,
        'JWT 应由「Header.Payload.Signature」三段组成，当前为 ${parts.length} 段',
      );
    }
    final header = _decodeSegment(parts[0], 'Header');
    final payload = _decodeSegment(parts[1], 'Payload');

    final now = DateTime.now().toUtc();
    final issuedAt = _timestamp(payload['iat']);
    final expiresAt = _timestamp(payload['exp']);
    final notBefore = _timestamp(payload['nbf']);

    return JwtDecoded(
      header: header,
      payload: payload,
      signature: parts[2],
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      notBefore: notBefore,
      isExpired: expiresAt != null && expiresAt.isBefore(now),
      isNotYetValid: notBefore != null && notBefore.isAfter(now),
    );
  }

  static Map<String, dynamic> _decodeSegment(String segment, String label) {
    if (segment.isEmpty) {
      throw AppException(AppErrorType.validation, '$label 段为空');
    }
    try {
      final normalized = _normalize(segment);
      final text = utf8.decode(base64Url.decode(normalized));
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw AppException(AppErrorType.validation, '$label 不是 JSON 对象');
      }
      return decoded.cast<String, dynamic>();
    } on AppException {
      rethrow;
    } on Object {
      throw AppException(
        AppErrorType.validation,
        '$label 段不是合法的 Base64URL 编码 JSON',
      );
    }
  }

  static String _normalize(String segment) {
    var value = segment.replaceAll('-', '+').replaceAll('_', '/');
    final remainder = value.length % 4;
    if (remainder == 2) {
      value += '==';
    } else if (remainder == 3) {
      value += '=';
    } else if (remainder == 1) {
      throw const FormatException('Base64URL 长度不合法');
    }
    return value;
  }

  static DateTime? _timestamp(Object? raw) {
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
    }
    if (raw is double) {
      return DateTime.fromMillisecondsSinceEpoch(
        (raw * 1000).round(),
        isUtc: true,
      );
    }
    if (raw is String) {
      final value = int.tryParse(raw);
      if (value != null) {
        return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
      }
    }
    return null;
  }
}
