import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/logger_utils.dart';

/// V3.3.1：日志脱敏与 Release 行为。
void main() {
  late List<String> lines;

  setUp(() {
    lines = <String>[];
    LoggerUtils.setSinkForTest(lines.add);
  });

  tearDown(() {
    LoggerUtils.setSinkForTest(null);
    LoggerUtils.configure(enableVerbose: true);
  });

  group('Release 日志级别', () {
    test('关闭 verbose 后不再输出 Debug/Info，但保留 Warning/Error', () {
      LoggerUtils.configure(enableVerbose: false);
      LoggerUtils.d('调试信息');
      LoggerUtils.i('普通信息');
      LoggerUtils.w('警告信息');
      LoggerUtils.e('错误信息');

      expect(lines, hasLength(2), reason: '线上仍需保留故障诊断能力');
      expect(lines[0], contains('[W]'));
      expect(lines[0], contains('警告信息'));
      expect(lines[1], contains('[E]'));
    });

    test('开启 verbose 时四个级别都输出', () {
      LoggerUtils.configure(enableVerbose: true);
      LoggerUtils.d('d');
      LoggerUtils.i('i');
      LoggerUtils.w('w');
      LoggerUtils.e('e');
      expect(lines, hasLength(4));
    });
  });

  group('日志脱敏', () {
    test('消息中的 otpauth / API Key / 验证码被脱敏', () {
      LoggerUtils.w(
        '用户输入 otpauth://totp/x?secret=JBSWY3DPEHPK3PXP '
        'key=sk-testFAKE1234567890abcdef 验证码：123456',
      );
      final line = lines.single;
      expect(line, isNot(contains('otpauth://')));
      expect(line, isNot(contains('JBSWY3DPEHPK3PXP')));
      expect(line, isNot(contains('sk-testFAKE')));
      expect(line, isNot(contains('123456')));
      // 普通文本保留，便于定位问题。
      expect(line, contains('用户输入'));
    });

    test('异常对象中的凭证也被脱敏', () {
      LoggerUtils.e(
        '请求失败',
        error: Exception(
          'server said: Authorization: Bearer abcdef1234567890XYZ',
        ),
      );
      final line = lines.single;
      expect(line, isNot(contains('abcdef1234567890XYZ')));
      expect(line, contains('请求失败'));
    });

    test('AppException 只输出业务消息与脱敏后的 detail', () {
      LoggerUtils.e(
        '恢复失败',
        error: const AppException(
          AppErrorType.validation,
          '密码错误',
          detail: 'header secret=SUPERSECRETVALUE123',
        ),
      );
      final line = lines.single;
      expect(line, contains('密码错误'));
      expect(line, isNot(contains('SUPERSECRETVALUE123')));
      expect(line, contains('AppException(validation)'));
    });

    test('超长日志被截断，避免日志文件膨胀', () {
      LoggerUtils.w('长' * 6000);
      expect(lines.single.length, lessThan(4200));
    });

    test('sanitizeForLog 与 redact 行为一致', () {
      const raw = 'token=sk-testFAKE1234567890abcdef';
      expect(LoggerUtils.sanitizeForLog(raw), isNot(contains('sk-testFAKE')));
      expect(LoggerUtils.redact(raw), LoggerUtils.sanitizeForLog(raw));
    });

    test('maskSecret 保留首尾各 4 位', () {
      expect(LoggerUtils.maskSecret('1234567890abcdef'), startsWith('1234'));
      expect(LoggerUtils.maskSecret('1234567890abcdef'), contains('cdef'));
      expect(LoggerUtils.maskSecret('short'), '***(len=5)');
      expect(LoggerUtils.maskSecret(null), 'null');
    });
  });
}
