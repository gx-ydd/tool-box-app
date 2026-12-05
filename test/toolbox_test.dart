import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/hash_utils.dart';
import 'package:zodiac/features/toolbox/domain/cron_expression.dart';
import 'package:zodiac/features/toolbox/domain/dev_text_tools.dart';
import 'package:zodiac/features/toolbox/domain/jwt_decoder.dart';
import 'package:zodiac/features/toolbox/domain/password_generator.dart';
import 'package:zodiac/features/toolbox/domain/subnet_calculator.dart';

void main() {
  group('JSON 工具', () {
    test('格式化与压缩保持语义', () {
      const raw = '{"name":"nginx","port":80,"tags":["web","proxy"]}';
      final formatted = DevTextTools.formatJson(raw);
      expect(formatted.output.contains('\n'), isTrue);
      expect(jsonDecode(formatted.output), jsonDecode(raw));
      final minified = DevTextTools.minifyJson(formatted.output);
      expect(minified.output, raw);
    });

    test('非法 JSON 提示行列位置', () {
      final error = DevTextTools.validateJson('{\n  "a": 1,\n}');
      expect(error, isNotNull);
      expect(error!.contains('第 3 行'), isTrue);
      expect(
        () => DevTextTools.formatJson('{oops}'),
        throwsA(isA<AppException>()),
      );
    });

    test('空输入被拒绝', () {
      expect(
        () => DevTextTools.formatJson('   '),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('Base64 工具', () {
    test('标准与 URL 安全模式可往返', () {
      const text = '运维 / ops?+=';
      final standard = DevTextTools.base64EncodeText(text);
      expect(DevTextTools.base64DecodeText(standard).output, text);
      final urlSafe = DevTextTools.base64EncodeText(text, urlSafe: true);
      expect(urlSafe.contains('='), isFalse);
      expect(urlSafe.contains('+'), isFalse);
      expect(urlSafe.contains('/'), isFalse);
      expect(
        DevTextTools.base64DecodeText(urlSafe, urlSafe: true).output,
        text,
      );
    });

    test('非法 Base64 抛出异常', () {
      expect(
        () => DevTextTools.base64DecodeText('%%%'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => DevTextTools.base64DecodeText(''),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('URL 工具', () {
    test('组件模式与完整 URL 模式', () {
      expect(
        DevTextTools.urlEncodeComponent('运维 2026&x=1'),
        '${Uri.encodeComponent('运维 2026')}%26x%3D1',
      );
      expect(DevTextTools.urlDecodeComponent('%E8%BF%90%E7%BB%B4'), '运维');
      const url = 'https://例子.com/路径?q=运维 2026';
      final encoded = DevTextTools.urlEncodeFull(url);
      expect(encoded.contains('https://'), isTrue);
      expect(encoded.contains(' '), isFalse);
      expect(DevTextTools.urlDecodeFull(encoded), url);
    });

    test('非法百分号转义抛出异常', () {
      expect(
        () => DevTextTools.urlDecodeComponent('%ZZ'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('UUID 与时间戳', () {
    test('UUID v4 格式与批量上限', () {
      final uuid = DevTextTools.uuidV4();
      expect(DevTextTools.isUuid(uuid), isTrue);
      expect(uuid.length, 36);
      final batch = DevTextTools.uuidBatch(5);
      expect(batch.length, 5);
      expect(batch.toSet().length, 5);
      expect(() => DevTextTools.uuidBatch(0), throwsA(isA<AppException>()));
    });

    test('秒级与毫秒级时间戳自动识别', () {
      final seconds = DevTextTools.parseTimestamp('1767225600');
      final millis = DevTextTools.parseTimestamp('1767225600000');
      expect(seconds, millis);
      expect(DevTextTools.toSeconds(seconds), 1767225600);
      expect(DevTextTools.toMilliseconds(seconds), 1767225600000);
      expect(
        () => DevTextTools.parseTimestamp('abc'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('Cron 解析', () {
    test('标准五字段下次执行时间正确', () {
      final cron = CronExpression.parse('0 3 * * *');
      final from = DateTime.utc(2026, 12, 4, 10, 30);
      final runs = cron.nextRuns(from: from, count: 2);
      expect(runs.first.hour, 3);
      expect(runs.first.minute, 0);
      expect(runs.first.day, 5);
      expect(runs.length, 2);
    });

    test('步长与列表语法', () {
      final cron = CronExpression.parse('*/15 9-18 * * 1-5');
      final runs = cron.nextRuns(
        from: DateTime.utc(2026, 12, 4, 8, 0),
        count: 3,
      );
      expect(runs, isNotEmpty);
      for (final run in runs) {
        expect(run.minute % 15, 0);
        expect(run.hour >= 9 && run.hour <= 18, isTrue);
      }
    });

    test('Quartz 六字段与扩展语法被明确拒绝', () {
      expect(
        () => CronExpression.parse('0 0 3 * * ?'),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('Quartz'),
          ),
        ),
      );
      expect(
        () => CronExpression.parse('0 0 L * *'),
        throwsA(isA<AppException>()),
      );
    });

    test('永不满足的表达式返回空结果而不是死循环', () {
      final cron = CronExpression.parse('0 0 31 2 *');
      final runs = cron.nextRuns(from: DateTime.utc(2026, 1, 1), count: 1);
      expect(runs, isEmpty);
    });

    test('中文语义描述包含时间与星期', () {
      expect(CronExpression.parse('0 3 * * *').describe(), contains('3'));
      expect(CronExpression.parse('30 9 * * 1').describe(), contains('周一'));
    });
  });

  group('JWT 解析', () {
    String buildToken(
      Map<String, dynamic> header,
      Map<String, dynamic> payload,
    ) {
      String encode(Map<String, dynamic> value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      return '${encode(header)}.${encode(payload)}.signature';
    }

    test('解析 Header / Payload 与时间字段', () {
      final expires = DateTime.now().add(const Duration(hours: 1));
      final token = buildToken(
        <String, dynamic>{'alg': 'HS256', 'typ': 'JWT'},
        <String, dynamic>{
          'sub': 'ops',
          'iss': 'zodiac',
          'exp': expires.millisecondsSinceEpoch ~/ 1000,
          'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'aud': <String>['api'],
        },
      );
      final decoded = JwtDecoder.decode(token);
      expect(decoded.algorithm, 'HS256');
      expect(decoded.subject, 'ops');
      expect(decoded.audience, <String>['api']);
      expect(decoded.isExpired, isFalse);
      expect(decoded.headerJson.contains('HS256'), isTrue);
    });

    test('过期 Token 被标记为已过期', () {
      final token = buildToken(
        <String, dynamic>{'alg': 'HS256'},
        <String, dynamic>{
          'exp':
              DateTime.now()
                  .subtract(const Duration(hours: 1))
                  .millisecondsSinceEpoch ~/
              1000,
        },
      );
      expect(JwtDecoder.decode(token).isExpired, isTrue);
    });

    test('段数与 Base64 错误被拒绝', () {
      expect(() => JwtDecoder.decode('abc.def'), throwsA(isA<AppException>()));
      expect(() => JwtDecoder.decode('..'), throwsA(isA<AppException>()));
      expect(
        () => JwtDecoder.decode('not-base64.also-bad.sig'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('IP 子网计算', () {
    test('/24 网络地址、广播地址与可用范围', () {
      final result = SubnetCalculator.parse('192.168.1.10/24');
      expect(result.networkAddress, '192.168.1.0');
      expect(result.broadcastAddress, '192.168.1.255');
      expect(result.firstUsable, '192.168.1.1');
      expect(result.lastUsable, '192.168.1.254');
      expect(result.usableHosts, 254);
      expect(result.mask, '255.255.255.0');
    });

    test('/31 按点对点链路处理', () {
      final result = SubnetCalculator.parse('10.0.0.0/31');
      expect(result.usableHosts, 2);
      expect(result.firstUsable, '10.0.0.0');
      expect(result.lastUsable, '10.0.0.1');
      expect(result.isPointToPoint, isTrue);
    });

    test('/32 单主机', () {
      final result = SubnetCalculator.parse('10.0.0.5/32');
      expect(result.usableHosts, 1);
      expect(result.networkAddress, '10.0.0.5');
      expect(result.broadcastAddress, '10.0.0.5');
      expect(result.firstUsable, '10.0.0.5');
    });

    test('非法输入被拒绝', () {
      expect(
        () => SubnetCalculator.parse('192.168.1.256/24'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => SubnetCalculator.parse('192.168.1.1/33'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => SubnetCalculator.parse('192.168.1'),
        throwsA(isA<AppException>()),
      );
    });

    test('网段包含判断与掩码转换', () {
      expect(SubnetCalculator.containsCidr('10.0.0.0/8', '10.2.3.4'), isTrue);
      expect(SubnetCalculator.containsCidr('10.0.0.0/8', '11.2.3.4'), isFalse);
      expect(SubnetCalculator.maskToPrefix('255.255.240.0'), 20);
      expect(
        () => SubnetCalculator.maskToPrefix('255.0.255.0'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('密码生成与哈希', () {
    test('长度与字符集符合选项', () {
      final generator = PasswordGenerator();
      final password = generator.generate(
        const PasswordOptions(length: 24, symbols: '!@#'),
      );
      expect(password.length, 24);
      expect(password.contains(RegExp('[a-z]')), isTrue);
      expect(password.contains(RegExp('[A-Z]')), isTrue);
      expect(password.contains(RegExp('[0-9]')), isTrue);
      expect(password.contains(RegExp('[!@#]')), isTrue);
    });

    test('排除易混淆字符', () {
      final generator = PasswordGenerator();
      for (var i = 0; i < 20; i++) {
        final password = generator.generate(
          const PasswordOptions(length: 40, excludeAmbiguous: true),
        );
        expect(password.contains('0'), isFalse);
        expect(password.contains('O'), isFalse);
        expect(password.contains('1'), isFalse);
        expect(password.contains('l'), isFalse);
        expect(password.contains('I'), isFalse);
      }
    });

    test('未选择任何字符集时报错', () {
      final generator = PasswordGenerator();
      expect(
        () => generator.generate(
          const PasswordOptions(
            useLowercase: false,
            useUppercase: false,
            useDigits: false,
            useSymbols: false,
          ),
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('批量生成数量受限', () {
      final generator = PasswordGenerator();
      expect(generator.generateBatch(const PasswordOptions(), 3).length, 3);
      expect(
        () => generator.generateBatch(const PasswordOptions(), 999),
        throwsA(isA<AppException>()),
      );
    });

    test('哈希标准向量', () {
      expect(
        HashUtils.hexOfText(HashAlgorithm.sha256, 'abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        HashUtils.hexOfText(HashAlgorithm.md5, 'abc'),
        '900150983cd24fb0d6963f7d28e17f72',
      );
      expect(
        HashUtils.hexOfText(HashAlgorithm.sha1, 'abc'),
        'a9993e364706816aba3e25717850c26c9cd0d89d',
      );
    });
  });
}
