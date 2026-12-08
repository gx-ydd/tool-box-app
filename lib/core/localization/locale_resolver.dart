import 'package:flutter/widgets.dart';

import 'app_locale.dart';

/// 系统语言 → 应用支持语言的解析规则。
///
/// 规则（V3.4.0 约定）：
/// 1. 按系统语言**优先顺序**逐个匹配，只比较 `languageCode`；
/// 2. 简体与繁体中文共用一个 `zh` 资源（内容为简体），因此 `zh_TW` / `zh_HK`
///    也会回退到简体中文，这是本次明确接受的回退策略；
/// 3. 最大努力不按 `countryCode` 分级：`en_GB` / `en_US` 都解析为英文；
/// 4. 全部不匹配时使用英文（[fallbackLocale]）。
///
/// 不使用字符串比较（例如 `locale == 'zh_CN'`）判断语言，
/// 否则 `zh_SG`、`zh_Hans_CN` 会被误判为英文。
class LocaleResolver {
  LocaleResolver._();

  static const Locale fallbackLocale = Locale('en');

  static const Locale chineseLocale = Locale('zh');

  static const Locale englishLocale = Locale('en');

  /// 应用实际支持的语言（与 `AppLocalizations.supportedLocales` 一致）。
  static const List<Locale> supportedLocales = <Locale>[
    englishLocale,
    chineseLocale,
  ];

  /// 解析单个 Locale：命中返回支持的语言，否则返回 null。
  static Locale? match(Locale locale) {
    switch (locale.languageCode.toLowerCase()) {
      case 'zh':
        return chineseLocale;
      case 'en':
        return englishLocale;
      default:
        return null;
    }
  }

  /// 按系统语言顺序解析；无匹配时回退英文。
  static Locale resolve(Iterable<Locale>? preferredLocales) {
    if (preferredLocales == null) return fallbackLocale;
    for (final locale in preferredLocales) {
      final matched = match(locale);
      if (matched != null) return matched;
    }
    return fallbackLocale;
  }

  /// 结合用户偏好与系统语言得到最终生效语言。
  static Locale effectiveLocale({
    required AppLocalePreference preference,
    required Iterable<Locale>? platformLocales,
  }) {
    final manual = preference.locale;
    if (manual != null) return manual;
    return resolve(platformLocales);
  }
}
