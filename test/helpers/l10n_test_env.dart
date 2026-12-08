import 'package:flutter/widgets.dart';
import 'package:zodiac/l10n/generated/app_localizations.dart';

/// Widget 测试的语言环境。
///
/// 页面文案已迁移到 ARB 资源（V3.4.0），任何 `pumpWidget(MaterialApp(...))`
/// 都必须注入 [AppLocalizations.delegate]，否则 `context.l10n` 取不到文案。
///
/// 默认语言刻意选择**简体中文**：现有用例大量断言中文原文，
/// 保持默认语言可以让这些断言继续有效；需要验证英文界面的用例
/// 显式传 [englishTestLocale]。
const Locale chineseTestLocale = Locale('zh');

const Locale englishTestLocale = Locale('en');

/// 与 `MaterialApp.localizationsDelegates` 配套使用。
const List<LocalizationsDelegate<dynamic>> testLocalizationsDelegates =
    AppLocalizations.localizationsDelegates;

/// 与 `MaterialApp.supportedLocales` 配套使用。
const List<Locale> testSupportedLocales = AppLocalizations.supportedLocales;
