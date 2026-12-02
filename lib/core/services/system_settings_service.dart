import 'package:flutter/services.dart';

import '../utils/logger_utils.dart';
import '../utils/platform_utils.dart';

/// Android 版本与应用标识，用于权限判断与排查日志。
class AndroidAppInfo {
  const AndroidAppInfo({
    required this.sdkInt,
    required this.targetSdk,
    required this.packageName,
  });

  final int sdkInt;
  final int targetSdk;
  final String packageName;

  /// Android 12（API 31）起才存在精确闹钟授权流程。
  bool get needsExactAlarmPermission => sdkInt >= 31;

  String get label => 'Android API $sdkInt · target $targetSdk · $packageName';
}

/// 打开系统精确闹钟授权页的结果。
enum ExactAlarmSettingsOutcome {
  /// 已打开应用对应的精确闹钟授权页。
  opened,

  /// 系统侧显示已授权，无需再打开。
  alreadyGranted,

  /// Android 12 以下，无需该权限。
  unsupported,

  /// 精确闹钟页不可用，已退化为应用详情页。
  appDetails,

  /// 所有入口都打不开。
  unavailable,
}

/// 系统级设置与限制的读取/跳转能力。
///
/// 通过轻量 MethodChannel 调用原生 API，避免为「打开通知设置」「电池优化检测」
/// 这类小功能引入额外插件依赖。
///
/// 约定：
/// - 返回值 `null` 表示**当前平台无法准确检测**，界面必须展示「未知」，
///   不得用 `false` 冒充检测结果；
/// - 厂商私有后台限制没有统一 API，一律返回 `null`。
class SystemSettingsService {
  const SystemSettingsService({
    MethodChannel channel = const MethodChannel('app.zodiac/system'),
  }) : _channel = channel;

  final MethodChannel _channel;

  /// 打开本应用的系统通知设置页。返回是否成功跳转。
  Future<bool> openNotificationSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'openNotificationSettings',
      );
      return result ?? false;
    } on MissingPluginException {
      LoggerUtils.w('当前平台未实现打开通知设置');
      return false;
    } on PlatformException catch (error) {
      LoggerUtils.w('打开通知设置失败：${error.message}');
      return false;
    }
  }

  /// 读取 Android SDK 版本与包名。非 Android 或通道不可用时返回 `null`。
  Future<AndroidAppInfo?> androidInfo() async {
    if (!PlatformUtils.isAndroid) return null;
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'androidInfo',
      );
      if (result == null) return null;
      final sdkInt = (result['sdkInt'] as num?)?.toInt();
      if (sdkInt == null) return null;
      return AndroidAppInfo(
        sdkInt: sdkInt,
        targetSdk: (result['targetSdk'] as num?)?.toInt() ?? 0,
        packageName: (result['packageName'] as String?) ?? '',
      );
    } on MissingPluginException {
      LoggerUtils.w('当前平台未实现 Android 信息读取');
      return null;
    } on PlatformException catch (error) {
      LoggerUtils.w('读取 Android 信息失败：${error.message}');
      return null;
    }
  }

  /// 直接打开系统「精确闹钟」授权页，作为插件的降级方案。
  ///
  /// 依次尝试：指定应用的授权页 → 系统闹钟和提醒列表 → 应用详情页。
  Future<ExactAlarmSettingsOutcome> openExactAlarmSettings() async {
    if (!PlatformUtils.isAndroid) return ExactAlarmSettingsOutcome.unsupported;
    try {
      final code = await _channel.invokeMethod<String>(
        'openExactAlarmSettings',
      );
      final outcome = switch (code) {
        'opened' => ExactAlarmSettingsOutcome.opened,
        'already_granted' => ExactAlarmSettingsOutcome.alreadyGranted,
        'unsupported' => ExactAlarmSettingsOutcome.unsupported,
        'app_details' => ExactAlarmSettingsOutcome.appDetails,
        _ => ExactAlarmSettingsOutcome.unavailable,
      };
      LoggerUtils.i('打开精确闹钟授权页：$code');
      return outcome;
    } on MissingPluginException {
      LoggerUtils.w('当前平台未实现精确闹钟授权跳转');
      return ExactAlarmSettingsOutcome.unavailable;
    } on PlatformException catch (error) {
      LoggerUtils.e('打开精确闹钟授权页失败', error: error);
      return ExactAlarmSettingsOutcome.unavailable;
    }
  }

  /// 是否已忽略电池优化（Android）。
  ///
  /// `true` = 已加入白名单；`false` = 仍受电池优化限制；`null` = 无法检测。
  Future<bool?> isIgnoringBatteryOptimizations() async {
    if (!PlatformUtils.isAndroid) return null;
    try {
      return await _channel.invokeMethod<bool>(
        'isIgnoringBatteryOptimizations',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      LoggerUtils.w('读取电池优化状态失败：${error.message}');
      return null;
    }
  }

  /// 请求忽略电池优化（弹出系统确认框）。
  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!PlatformUtils.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestIgnoreBatteryOptimizations',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      LoggerUtils.w('请求忽略电池优化失败：${error.message}');
      return false;
    }
  }

  /// 系统是否限制了应用后台运行（Android 9+）。
  ///
  /// `null` 表示当前系统/厂商不支持检测，界面展示为「未知」。
  Future<bool?> isBackgroundRestricted() async {
    if (!PlatformUtils.isAndroid) return null;
    try {
      return await _channel.invokeMethod<bool>('isBackgroundRestricted');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      LoggerUtils.w('读取后台限制状态失败：${error.message}');
      return null;
    }
  }
}
