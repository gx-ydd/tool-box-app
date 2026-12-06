import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

import '../constants/app_constants.dart';
import '../exceptions/app_exception.dart';

/// 加密参数，随密文一起保存（不包含任何密钥）。
class EncryptionHeader {
  const EncryptionHeader({
    this.algorithm = EncryptionService.algorithm,
    this.kdf = EncryptionService.kdf,
    required this.iterations,
    required this.saltBase64,
    required this.nonceBase64,
  });

  final String algorithm;
  final String kdf;
  final int iterations;
  final String saltBase64;
  final String nonceBase64;

  Map<String, Object?> toJson() => <String, Object?>{
    'algorithm': algorithm,
    'kdf': kdf,
    'kdf_params': <String, Object?>{'iterations': iterations},
    'salt': saltBase64,
    'nonce': nonceBase64,
  };

  factory EncryptionHeader.fromJson(Map<String, Object?> json) {
    final params = json['kdf_params'];
    final iterations = params is Map
        ? (params['iterations'] as num?)?.toInt()
        : null;
    return EncryptionHeader(
      algorithm: (json['algorithm'] as String?) ?? EncryptionService.algorithm,
      kdf: (json['kdf'] as String?) ?? EncryptionService.kdf,
      iterations: iterations ?? AppConstants.backupKdfIterations,
      saltBase64: (json['salt'] as String?) ?? '',
      nonceBase64: (json['nonce'] as String?) ?? '',
    );
  }
}

/// 认证加密结果。
class EncryptedPayload {
  const EncryptedPayload({
    required this.header,
    required this.ciphertextBase64,
    required this.tagBase64,
  });

  final EncryptionHeader header;
  final String ciphertextBase64;
  final String tagBase64;

  Map<String, Object?> toJson() => <String, Object?>{
    ...header.toJson(),
    'ciphertext': ciphertextBase64,
    'authentication_tag': tagBase64,
  };
}

/// 认证加密服务：AES-256-GCM + PBKDF2-HMAC-SHA256。
///
/// 安全约定：
/// - 每次加密使用密码学安全随机数生成 Salt 与 Nonce；
/// - 不使用固定 Salt / Nonce，不硬编码密钥；
/// - 附加认证数据（AAD）用于绑定文件头元数据，防止篡改；
/// - 解密失败统一抛出「密码错误或文件已损坏」，不区分内部原因。
class EncryptionService {
  EncryptionService({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  static const String algorithm = 'AES-256-GCM';
  static const String kdf = 'PBKDF2-HMAC-SHA256';

  static const int _keyBytes = 32;
  static const int _saltBytes = 16;
  static const int _nonceBytes = 12;
  static const int _tagBytes = 16;

  /// 加密明文；[aad] 参与认证，解密时必须提供完全一致的内容。
  ///
  /// [iterations] 仅用于测试与历史格式兼容，正式路径始终使用
  /// [AppConstants.backupKdfIterationsCurrent]。
  EncryptedPayload encrypt({
    required List<int> plaintext,
    required String password,
    List<int> aad = const <int>[],
    int? iterations,
  }) {
    if (password.isEmpty) {
      throw const AppException(AppErrorType.validation, '备份密码不能为空');
    }
    final salt = _randomBytes(_saltBytes);
    final nonce = _randomBytes(_nonceBytes);
    final rounds = iterations ?? AppConstants.backupKdfIterationsCurrent;
    final key = deriveKey(password: password, salt: salt, iterations: rounds);

    final cipher = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        true,
        pc.AEADParameters(
          pc.KeyParameter(key),
          _tagBytes * 8,
          nonce,
          Uint8List.fromList(aad),
        ),
      );
    final output = cipher.process(Uint8List.fromList(plaintext));
    final ciphertext = output.sublist(0, output.length - _tagBytes);
    final tag = output.sublist(output.length - _tagBytes);

    return EncryptedPayload(
      header: EncryptionHeader(
        iterations: rounds,
        saltBase64: base64Encode(salt),
        nonceBase64: base64Encode(nonce),
      ),
      ciphertextBase64: base64Encode(ciphertext),
      tagBase64: base64Encode(tag),
    );
  }

  /// 解密；密码错误或内容被篡改时抛出 [AppException]。
  Uint8List decrypt({
    required EncryptedPayload payload,
    required String password,
    List<int> aad = const <int>[],
  }) {
    final header = payload.header;
    if (header.algorithm != algorithm || header.kdf != kdf) {
      throw const AppException(
        AppErrorType.validation,
        '不支持的加密算法，请使用本应用的新版本打开该文件',
      );
    }
    // 参数边界：过低是弱参数，过高会被恶意文件用来制造长时间计算（DoS）。
    // 旧备份的 120000 次必须仍在可接受区间内。
    if (header.iterations < AppConstants.backupKdfMinIterations ||
        header.iterations > AppConstants.backupKdfMaxIterations) {
      throw const AppException(
        AppErrorType.validation,
        '备份文件的密码派生参数超出安全范围，已拒绝解析',
      );
    }
    try {
      final salt = base64Decode(header.saltBase64);
      final nonce = base64Decode(header.nonceBase64);
      final ciphertext = base64Decode(payload.ciphertextBase64);
      final tag = base64Decode(payload.tagBase64);
      if (salt.length != _saltBytes ||
          nonce.length != _nonceBytes ||
          tag.length != _tagBytes) {
        throw const FormatException('加密参数长度不正确');
      }
      if (ciphertext.isEmpty) {
        throw const FormatException('密文为空');
      }
      final key = deriveKey(
        password: password,
        salt: salt,
        iterations: header.iterations,
      );
      final cipher = pc.GCMBlockCipher(pc.AESEngine())
        ..init(
          false,
          pc.AEADParameters(
            pc.KeyParameter(key),
            _tagBytes * 8,
            nonce,
            Uint8List.fromList(aad),
          ),
        );
      final input = Uint8List.fromList(<int>[...ciphertext, ...tag]);
      return cipher.process(input);
    } on AppException {
      rethrow;
    } on Object {
      throw const AppException(AppErrorType.validation, '无法解密：密码错误或文件已损坏');
    }
  }

  /// PBKDF2-HMAC-SHA256 派生 32 字节密钥。
  Uint8List deriveKey({
    required String password,
    required List<int> salt,
    required int iterations,
  }) {
    final derivator = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA256Digest(), 64))
      ..init(
        pc.Pbkdf2Parameters(Uint8List.fromList(salt), iterations, _keyBytes),
      );
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }
}
