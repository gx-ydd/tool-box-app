import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/encryption_service.dart';

void main() {
  group('认证加密（AES-256-GCM + PBKDF2）', () {
    final service = EncryptionService();

    test('加密后可解密还原', () {
      const password = 'S3cure-Passw0rd!';
      final plaintext = utf8.encode('运维备份内容 {"a":1}');
      final aad = utf8.encode('ops_backup|1|business_data');
      final encrypted = service.encrypt(
        plaintext: plaintext,
        password: password,
        aad: aad,
      );
      final decrypted = service.decrypt(
        payload: encrypted,
        password: password,
        aad: aad,
      );
      expect(decrypted, plaintext);
    });

    test('密码错误时解密失败', () {
      final encrypted = service.encrypt(
        plaintext: utf8.encode('secret'),
        password: 'correct-password',
      );
      expect(
        () => service.decrypt(payload: encrypted, password: 'wrong-password'),
        throwsA(isA<AppException>()),
      );
    });

    test('密文被篡改时解密失败', () {
      final encrypted = service.encrypt(
        plaintext: utf8.encode('payload content'),
        password: 'correct-password',
      );
      final bytes = base64Decode(encrypted.ciphertextBase64);
      bytes[0] = bytes[0] ^ 0xFF;
      final tampered = EncryptedPayload(
        header: encrypted.header,
        ciphertextBase64: base64Encode(bytes),
        tagBase64: encrypted.tagBase64,
      );
      expect(
        () => service.decrypt(payload: tampered, password: 'correct-password'),
        throwsA(isA<AppException>()),
      );
    });

    test('AAD 不一致时解密失败（文件头篡改检测）', () {
      final encrypted = service.encrypt(
        plaintext: utf8.encode('payload'),
        password: 'correct-password',
        aad: utf8.encode('header-v1'),
      );
      expect(
        () => service.decrypt(
          payload: encrypted,
          password: 'correct-password',
          aad: utf8.encode('header-v2'),
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('每次加密使用不同的 Salt 与 Nonce', () {
      final first = service.encrypt(
        plaintext: utf8.encode('same content'),
        password: 'same-password',
      );
      final second = service.encrypt(
        plaintext: utf8.encode('same content'),
        password: 'same-password',
      );
      expect(first.header.saltBase64, isNot(second.header.saltBase64));
      expect(first.header.nonceBase64, isNot(second.header.nonceBase64));
      expect(first.ciphertextBase64, isNot(second.ciphertextBase64));
    });

    test('拒绝空密码', () {
      expect(
        () => service.encrypt(plaintext: <int>[1, 2, 3], password: ''),
        throwsA(isA<AppException>()),
      );
    });

    test('拒绝超出范围的 KDF 迭代次数', () {
      final encrypted = service.encrypt(
        plaintext: utf8.encode('x'),
        password: 'password-123',
      );
      final hostile = EncryptedPayload(
        header: EncryptionHeader(
          iterations: 5000000,
          saltBase64: encrypted.header.saltBase64,
          nonceBase64: encrypted.header.nonceBase64,
        ),
        ciphertextBase64: encrypted.ciphertextBase64,
        tagBase64: encrypted.tagBase64,
      );
      expect(
        () => service.decrypt(payload: hostile, password: 'password-123'),
        throwsA(isA<AppException>()),
      );
    });

    test('头部参数可序列化并回读', () {
      final encrypted = service.encrypt(
        plaintext: utf8.encode('data'),
        password: 'password-123',
      );
      final json = encrypted.toJson();
      final restored = EncryptionHeader.fromJson(json);
      expect(restored.iterations, encrypted.header.iterations);
      expect(restored.saltBase64, encrypted.header.saltBase64);
      expect(restored.nonceBase64, encrypted.header.nonceBase64);
      expect(restored.algorithm, EncryptionService.algorithm);
      expect(restored.kdf, EncryptionService.kdf);
    });
  });
}
