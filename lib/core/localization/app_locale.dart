import 'package:flutter/widgets.dart';

/// 应用语言偏好（持久化值）。
///
/// 只保存**稳定标识**，不保存 Locale 对象或显示名称：
/// - [system]：跟随系统语言；
/// - [english]：强制英文；
/// - [chinese]：强制简体中文。
enum AppLocalePreference {
  system('system'),
  english('en'),
  chinese('zh');

  const AppLocalePreference(this.wire);

  /// 持久化标识（写入 `app.locale` 配置）。
  final String wire;

  /// 是否跟随系统语言。
  bool get isSystem => this == AppLocalePreference.system;

  /// 手动指定时对应的 Locale；跟随系统返回 null。
  Locale? get locale {
    switch (this) {
      case AppLocalePreference.system:
        return null;
      case AppLocalePreference.english:
        return const Locale('en');
      case AppLocalePreference.chinese:
        return const Locale('zh');
    }
  }

  /// 宽松解析：兼容历史/未来写入的等价标识（如 `zh_Hans`、`en_US`）。
  static AppLocalePreference fromWire(String? value) {
    final raw = (value ?? '').trim().toLowerCase().replaceAll('_', '-');
    if (raw.isEmpty || raw == system.wire) return system;
    if (raw == 'en' || raw.startsWith('en-')) return english;
    if (raw == 'zh' || raw.startsWith('zh-')) return chinese;
    // 无法识别的值一律回到「跟随系统」，避免脏配置把界面锁死在未知语言。
    return system;
  }
}
