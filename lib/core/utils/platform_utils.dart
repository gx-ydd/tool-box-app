import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// 平台判断及平台差异处理。
class PlatformUtils {
  PlatformUtils._();

  static bool get isWeb => kIsWeb;

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static bool get isIOS => !kIsWeb && Platform.isIOS;

  static bool get isMobile => isAndroid || isIOS;

  /// 用于单元测试环境（Flutter test 运行在桌面 VM 上）。
  static bool get isTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
}
