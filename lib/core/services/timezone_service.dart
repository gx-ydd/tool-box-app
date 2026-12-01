import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

import '../utils/logger_utils.dart';

/// 时区服务。
///
/// 负责初始化 `timezone` 数据库并把 `tz.local` 指向设备当前时区，
/// 供周期任务计算与本地通知调度使用。
class TimezoneService {
  TimezoneService();

  /// 无法获取设备时区时的兜底时区。
  static const String fallbackZone = 'Asia/Shanghai';

  String _name = fallbackZone;
  tz.Location _location = tz.UTC;

  String get name => _name;

  tz.Location get location => _location;

  bool get isInitialized => _initialized;
  bool _initialized = false;

  /// 仅用于测试：直接指定时区，跳过平台通道。
  factory TimezoneService.forTesting(String zone) {
    timezone_data.initializeTimeZones();
    final location = tz.getLocation(zone);
    tz.setLocalLocation(location);
    return TimezoneService()
      .._name = zone
      .._location = location
      .._initialized = true;
  }

  /// 初始化时区数据。重复调用是安全的。
  Future<String> initialize() async {
    if (_initialized) return _name;
    timezone_data.initializeTimeZones();

    try {
      final info = await FlutterTimezone.getLocalTimezone();
      final identifier = info.identifier;
      _location = tz.getLocation(identifier);
      _name = identifier;
    } catch (error) {
      LoggerUtils.w('获取设备时区失败，回退到 $fallbackZone：$error');
      _name = fallbackZone;
      _location = tz.getLocation(fallbackZone);
    }

    tz.setLocalLocation(_location);
    _initialized = true;
    LoggerUtils.i('当前时区：$_name');
    return _name;
  }

  /// 将 UTC 时间转换为设备时区的 [tz.TZDateTime]。
  tz.TZDateTime toZoned(DateTime value) =>
      tz.TZDateTime.from(value.toUtc(), _location);

  /// 当前时区时间。
  tz.TZDateTime now() => tz.TZDateTime.now(_location);
}
