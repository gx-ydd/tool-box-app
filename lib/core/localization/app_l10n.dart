import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';
import 'locale_resolver.dart';

/// 无 `BuildContext` 场景下的文案与语言访问。
///
/// 需要它的场景很少，但都绕不开：本地通知、后台回调、纯 Dart 服务层
/// （内置分类名称、错误消息、FeatureRegistry 名称）在构建界面之外，
/// 拿不到 `AppLocalizations.of(context)`。
///
/// 约束：
/// - **Widget 层禁止**使用 [AppL10n]，一律 `context.l10n`，否则语言切换后
///   界面不会重建（静默显示旧语言）；
/// - 生效语言由 `MaterialApp` 的语言解析回调写入，保证与界面完全一致；
/// - 读取失败时回退英文，绝不抛异常（后台通知不能因缺翻译而崩）。
class AppL10n {
  AppL10n._();

  static Locale _locale = LocaleResolver.fallbackLocale;

  /// 当前生效语言（英文或简体中文）。
  static Locale get locale => _locale;

  /// 当前生效语言的文案集合。
  static AppLocalizations get strings {
    try {
      return lookupAppLocalizations(_locale);
    } on Object {
      // 理论上不会发生：[_locale] 只会被写成受支持的语言。
      return lookupAppLocalizations(LocaleResolver.fallbackLocale);
    }
  }

  /// 由界面语言解析流程写入；值未变化时不产生额外开销。
  static void sync(Locale locale) {
    final matched = LocaleResolver.match(locale);
    if (matched != null && matched != _locale) {
      _locale = matched;
    }
  }

  /// 测试用：强制设置生效语言。
  @visibleForTesting
  static set debugLocale(Locale locale) {
    _locale = LocaleResolver.match(locale) ?? LocaleResolver.fallbackLocale;
  }
}
