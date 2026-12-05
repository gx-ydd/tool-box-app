import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/base32.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_category.dart';
import 'package:zodiac/features/authenticator/domain/services/totp_service.dart';

void main() {
  group('Base32', () {
    test('RFC 4648 标准向量解码正确', () {
      expect(String.fromCharCodes(Base32.decode('MZXW6===')), 'foo');
      expect(String.fromCharCodes(Base32.decode('MZXW6YTBOI======')), 'foobar');
      expect(
        String.fromCharCodes(Base32.decode('JBSWY3DPEBLW64TMMQ======')),
        'Hello World',
      );
    });

    test('编码后再解码可还原（含填充与否）', () {
      final bytes = utf8.encode('运维 Ops 2026');
      final encoded = Base32.encode(bytes, padding: true);
      expect(Base32.decode(encoded), bytes);
      final noPadding = Base32.encode(bytes);
      expect(noPadding.contains('='), isFalse);
      expect(Base32.decode(noPadding), bytes);
    });

    test('大小写、空格与连字符被忽略', () {
      expect(Base32.decode('jbsw y3dp-eblw 64tm'), isNotEmpty);
    });

    test('非法字符抛出格式错误', () {
      expect(() => Base32.decode('ABC1'), throwsFormatException);
      expect(Base32.isValid('ABC1'), isFalse);
      expect(Base32.isValid(''), isFalse);
      expect(Base32.isValid('JBSWY3DPEHPK3PXP'), isTrue);
    });
  });

  group('TOTP（RFC 6238 标准向量）', () {
    TotpService serviceAt(int unixSeconds) => TotpService(
      clock: () =>
          DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000, isUtc: true),
    );

    final sha1Key = Base32.encode(utf8.encode('12345678901234567890'));
    final sha256Key = Base32.encode(
      utf8.encode('12345678901234567890123456789012'),
    );
    final sha512Key = Base32.encode(
      utf8.encode(
        '1234567890123456789012345678901234567890'
        '123456789012345678901234',
      ),
    );

    // RFC 6238 附录 B：8 位验证码。
    final vectors = <({int time, String sha1, String sha256, String sha512})>[
      (time: 59, sha1: '94287082', sha256: '46119246', sha512: '90693936'),
      (
        time: 1111111109,
        sha1: '07081804',
        sha256: '68084774',
        sha512: '25091201',
      ),
      (
        time: 1111111111,
        sha1: '14050471',
        sha256: '67062674',
        sha512: '99943326',
      ),
      (
        time: 1234567890,
        sha1: '89005924',
        sha256: '91819424',
        sha512: '93441116',
      ),
      (
        time: 2000000000,
        sha1: '69279037',
        sha256: '90698825',
        sha512: '38618901',
      ),
      (
        time: 20000000000,
        sha1: '65353130',
        sha256: '77737706',
        sha512: '47863826',
      ),
    ];

    for (final vector in vectors) {
      test('T=${vector.time} 的 SHA1/SHA256/SHA512 结果与标准一致', () {
        expect(
          serviceAt(vector.time).generateCode(
            secret: sha1Key,
            algorithm: MfaAlgorithm.sha1,
            digits: 8,
          ),
          vector.sha1,
        );
        expect(
          serviceAt(vector.time).generateCode(
            secret: sha256Key,
            algorithm: MfaAlgorithm.sha256,
            digits: 8,
          ),
          vector.sha256,
        );
        expect(
          serviceAt(vector.time).generateCode(
            secret: sha512Key,
            algorithm: MfaAlgorithm.sha512,
            digits: 8,
          ),
          vector.sha512,
        );
      });
    }

    test('6 位验证码为 8 位结果的后 6 位', () {
      final service = serviceAt(59);
      expect(service.generateCode(secret: sha1Key, digits: 6), '287082');
    });

    test('时间窗口剩余秒数在周期边界正确', () {
      final service = serviceAt(59);
      final window = service.generateWindow(secret: sha1Key, periodSeconds: 30);
      expect(window.remainingSeconds, 1);
      expect(window.counter, 1);
      expect(window.code, '287082');

      final atBoundary = serviceAt(60);
      final next = atBoundary.generateWindow(
        secret: sha1Key,
        periodSeconds: 30,
      );
      expect(next.counter, 2);
      expect(next.remainingSeconds, 30);
    });

    test('验证码随真实时间变化，不使用递增计数器', () {
      final first = serviceAt(60).generateCode(secret: sha1Key);
      final second = serviceAt(90).generateCode(secret: sha1Key);
      expect(first, isNot(second));
    });

    test('非法密钥与非法周期抛出可读异常', () {
      final service = TotpService();
      expect(
        () => service.generateCode(secret: ''),
        throwsA(isA<AppException>()),
      );
      expect(
        () => service.generateCode(secret: 'ABC1'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => service.generateCode(secret: sha1Key, digits: 7),
        throwsA(isA<AppException>()),
      );
      expect(
        () => service.generateCode(secret: sha1Key, periodSeconds: 5),
        throwsA(isA<AppException>()),
      );
    });

    test('密钥中的空格与短横线不影响结果', () {
      final service = serviceAt(59);
      final spaced = sha1Key.split('').map((char) => '$char ').join();
      expect(service.generateCode(secret: spaced, digits: 8), '94287082');
    });
  });
}
