import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/base32.dart';
import '../../data/models/mfa_category.dart';

/// 一次 TOTP 计算的时间窗口。
class TotpWindow {
  const TotpWindow({
    required this.code,
    required this.periodSeconds,
    required this.remainingSeconds,
    required this.counter,
  });

  final String code;
  final int periodSeconds;

  /// 当前验证码剩余有效秒数（1 ~ periodSeconds）。
  final int remainingSeconds;

  /// 时间步序号（floor(unixSeconds / period)）。
  final int counter;

  /// 进度：0 表示刚开始，1 表示即将失效。
  double get progress => 1 - (remainingSeconds / periodSeconds);
}

/// RFC 6238 TOTP 实现。
///
/// 约定：
/// - 每次都用设备当前真实 Unix 时间重新计算，禁止递增计数器模拟时间；
/// - 密钥只在内存中出现，禁止写日志；
/// - 支持 SHA1 / SHA256 / SHA512，6 位或 8 位验证码。
class TotpService {
  TotpService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// 计算动态验证码（不返回密钥信息）。
  String generateCode({
    required String secret,
    MfaAlgorithm algorithm = MfaAlgorithm.sha1,
    int digits = 6,
    int periodSeconds = 30,
    DateTime? at,
  }) {
    return _compute(
      secret: secret,
      algorithm: algorithm,
      digits: digits,
      periodSeconds: periodSeconds,
      at: at,
    ).code;
  }

  /// 计算验证码与剩余时间，供列表页共享同一结果。
  TotpWindow generateWindow({
    required String secret,
    MfaAlgorithm algorithm = MfaAlgorithm.sha1,
    int digits = 6,
    int periodSeconds = 30,
    DateTime? at,
  }) {
    final now = (at ?? _clock()).toUtc();
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final period = _validPeriod(periodSeconds);
    final remaining = period - (seconds % period);
    final result = _compute(
      secret: secret,
      algorithm: algorithm,
      digits: digits,
      periodSeconds: period,
      at: now,
    );
    return TotpWindow(
      code: result.code,
      periodSeconds: period,
      remainingSeconds: remaining == 0 ? period : remaining,
      counter: result.counter,
    );
  }

  /// 直接按 RFC 6238 计算，用于标准测试向量验证。
  String hmacBasedCode({
    required List<int> key,
    required MfaAlgorithm algorithm,
    required int digits,
    required int counter,
  }) {
    final message = Uint8List(8);
    var value = counter;
    for (var i = 7; i >= 0; i--) {
      message[i] = value & 0xFF;
      value >>= 8;
    }
    final mac = Hmac(_digest(algorithm), key).convert(message).bytes;
    final offset = mac[mac.length - 1] & 0x0F;
    final binary =
        ((mac[offset] & 0x7F) << 24) |
        ((mac[offset + 1] & 0xFF) << 16) |
        ((mac[offset + 2] & 0xFF) << 8) |
        (mac[offset + 3] & 0xFF);
    var modulus = 1;
    for (var i = 0; i < digits; i++) {
      modulus *= 10;
    }
    return (binary % modulus).toString().padLeft(digits, '0');
  }

  ({String code, int counter}) _compute({
    required String secret,
    required MfaAlgorithm algorithm,
    required int digits,
    required int periodSeconds,
    DateTime? at,
  }) {
    final normalized = secret.replaceAll(RegExp(r'[\s\-=]'), '');
    if (normalized.isEmpty) {
      throw const AppException(AppErrorType.validation, '密钥为空，无法生成验证码');
    }
    if (digits != 6 && digits != 8) {
      throw const AppException(AppErrorType.validation, '验证码位数只支持 6 位或 8 位');
    }
    final List<int> key;
    try {
      key = Base32.decode(normalized);
    } on FormatException catch (error) {
      throw AppException(AppErrorType.validation, '密钥格式不正确：${error.message}');
    }
    if (key.isEmpty) {
      throw const AppException(AppErrorType.validation, '密钥格式不正确');
    }
    final now = (at ?? _clock()).toUtc();
    final seconds = now.millisecondsSinceEpoch ~/ 1000;
    final counter = seconds ~/ _validPeriod(periodSeconds);
    return (
      code: hmacBasedCode(
        key: key,
        algorithm: algorithm,
        digits: digits,
        counter: counter,
      ),
      counter: counter,
    );
  }

  int _validPeriod(int periodSeconds) {
    if (periodSeconds < 10 || periodSeconds > 600) {
      throw const AppException(
        AppErrorType.validation,
        '验证码周期超出支持范围（10 ~ 600 秒）',
      );
    }
    return periodSeconds;
  }

  Hash _digest(MfaAlgorithm algorithm) {
    switch (algorithm) {
      case MfaAlgorithm.sha1:
        return sha1;
      case MfaAlgorithm.sha256:
        return sha256;
      case MfaAlgorithm.sha512:
        return sha512;
    }
  }
}
