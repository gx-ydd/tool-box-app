import 'dart:math';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';

/// 密码生成选项。
class PasswordOptions {
  const PasswordOptions({
    this.length = 16,
    this.useLowercase = true,
    this.useUppercase = true,
    this.useDigits = true,
    this.useSymbols = true,
    this.excludeAmbiguous = true,
    this.symbols = defaultSymbols,
  });

  static const String defaultSymbols = '!@#\$%^&*()-_=+[]{};:,.?';

  final int length;
  final bool useLowercase;
  final bool useUppercase;
  final bool useDigits;
  final bool useSymbols;

  /// 排除易混淆字符（0/O、1/l/I 等）。
  final bool excludeAmbiguous;

  final String symbols;
}

/// 密码学安全随机密码生成器。
///
/// 使用 `Random.secure()`，禁止使用普通 `Random`；
/// 生成结果不保存、不记录日志。
class PasswordGenerator {
  PasswordGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  static const String lowercase = 'abcdefghijklmnopqrstuvwxyz';
  static const String uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  static const String digits = '0123456789';

  /// 易混淆字符，排除后仍能保证各类字符集非空。
  static const String ambiguous = '0Oo1lI|`';

  String generate(PasswordOptions options) {
    final pools = <String>[];
    String filter(String source) {
      if (!options.excludeAmbiguous) return source;
      return source.split('').where((char) => !ambiguous.contains(char)).join();
    }

    if (options.useLowercase) pools.add(filter(lowercase));
    if (options.useUppercase) pools.add(filter(uppercase));
    if (options.useDigits) pools.add(filter(digits));
    if (options.useSymbols) pools.add(filter(options.symbols));

    if (pools.isEmpty) {
      throw const AppException(AppErrorType.validation, '至少需要选择一种字符类型');
    }
    if (options.length < 6) {
      throw const AppException(AppErrorType.validation, '密码长度至少 6 位');
    }
    if (options.length > 128) {
      throw const AppException(AppErrorType.validation, '密码长度不能超过 128 位');
    }

    final all = pools.join();
    // 先保证每类字符至少出现一次（长度足够时），再随机填充。
    final chars = <String>[];
    for (final pool in pools) {
      if (chars.length < options.length) {
        chars.add(pool[_random.nextInt(pool.length)]);
      }
    }
    while (chars.length < options.length) {
      chars.add(all[_random.nextInt(all.length)]);
    }
    // Fisher-Yates 洗牌，避免各类字符位置固定。
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final temp = chars[i];
      chars[i] = chars[j];
      chars[j] = temp;
    }
    return chars.join();
  }

  List<String> generateBatch(PasswordOptions options, int count) {
    if (count < 1 || count > AppConstants.maxBatchGenerateCount) {
      throw AppException(
        AppErrorType.validation,
        '单次可生成 1 ~ ${AppConstants.maxBatchGenerateCount} 条密码',
      );
    }
    return List<String>.generate(count, (_) => generate(options));
  }

  /// 粗略强度评估（仅用于界面提示，不代表真实熵值）。
  static PasswordStrength estimate(PasswordOptions options) {
    var poolSize = 0;
    if (options.useLowercase) poolSize += 26;
    if (options.useUppercase) poolSize += 26;
    if (options.useDigits) poolSize += 10;
    if (options.useSymbols) poolSize += options.symbols.length;
    if (poolSize == 0) return PasswordStrength.weak;
    final bits = options.length * (log(poolSize) / ln2);
    if (bits >= 90) return PasswordStrength.excellent;
    if (bits >= 70) return PasswordStrength.strong;
    if (bits >= 50) return PasswordStrength.medium;
    return PasswordStrength.weak;
  }
}

enum PasswordStrength {
  weak('弱'),
  medium('中'),
  strong('强'),
  excellent('极强');

  const PasswordStrength(this.label);

  final String label;
}
