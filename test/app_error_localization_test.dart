import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/localization/app_error_messages.dart';
import 'package:zodiac/core/localization/app_l10n.dart';

/// R05：业务异常按稳定 code 本地化，而不是固化某一时刻的文案。
void main() {
  tearDown(() => AppL10n.debugLocale = const Locale('en'));

  test('同一个异常对象在不同语言下给出对应文案', () {
    const error = AppException(
      AppErrorType.unauthorized,
      'API Key 无效或没有访问权限，请检查配置',
      code: AppErrorMessages.aiKeyInvalid,
    );

    AppL10n.debugLocale = const Locale('en');
    final english = userMessageOf(error);
    AppL10n.debugLocale = const Locale('zh');
    final chinese = userMessageOf(error);

    expect(english, isNot(chinese));
    expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(english), isFalse);
    expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(chinese), isTrue);
  });

  test('带参数的错误文案使用参数而不是拼接', () {
    const error = AppException(
      AppErrorType.server,
      'AI 服务暂时不可用（503），请稍后重试',
      code: AppErrorMessages.aiServerUnavailable,
      params: <String, Object?>{'status': '503'},
    );

    AppL10n.debugLocale = const Locale('en');
    expect(userMessageOf(error), contains('503'));
  });

  test('没有 code 的异常保留原 message（不因接入本地化而空白）', () {
    const error = AppException(AppErrorType.validation, '自定义业务提示');
    AppL10n.debugLocale = const Locale('en');
    expect(userMessageOf(error), '自定义业务提示');
  });

  test('非 AppException 一律使用兜底文案，不泄露原始异常', () {
    final error = StateError('internal detail should not leak');
    expect(
      userMessageOf(error, fallback: '兜底提示'),
      '兜底提示',
      reason: '原始异常只写日志，禁止出现在界面',
    );
  });

  test('未登记的错误码不会吞掉文案', () {
    const error = AppException(
      AppErrorType.unknown,
      '未登记的业务提示',
      code: 'unknown.code.not.registered',
    );
    expect(userMessageOf(error), '未登记的业务提示');
  });

  test('脱敏后的技术细节仍然保留在 detail 中', () {
    const error = AppException(
      AppErrorType.network,
      '无法连接到 AI 服务，请检查网络与 Base URL',
      detail: 'DioException: connection error',
      code: AppErrorMessages.aiNetwork,
    );
    expect(error.detail, contains('DioException'));
    // 展示层不包含技术细节。
    expect(userMessageOf(error), isNot(contains('DioException')));
  });
}
