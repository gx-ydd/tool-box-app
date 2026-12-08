import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/storage_keys.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/localization/app_locale.dart';
import '../../core/localization/locale_resolver.dart';
import 'core_providers.dart';

/// 应用语言偏好（跟随系统 / 英文 / 简体中文）。
///
/// 约定：
/// - 默认 `system`，首次安装不写配置也能正确跟随系统；
/// - 只持久化稳定标识，不保存显示名称；
/// - 切换语言不触碰数据库、不改任务与通知、不重建 Provider，
///   界面通过 `Localizations` 依赖自动重建；
/// - 同时把生效语言同步给 [AppL10n]，供通知等无 `BuildContext` 场景使用。
class LocalePreferenceNotifier extends Notifier<AppLocalePreference> {
  @override
  AppLocalePreference build() {
    final stored = ref
        .watch(storageServiceProvider)
        .getString(StorageKeys.appLocale);
    final preference = AppLocalePreference.fromWire(stored);
    _syncGlobal(preference);
    return preference;
  }

  Future<void> set(AppLocalePreference preference) async {
    if (preference == state) return;
    state = preference;
    _syncGlobal(preference);
    await ref
        .read(storageServiceProvider)
        .setString(StorageKeys.appLocale, preference.wire);
  }

  /// 系统语言变化时由 `MaterialApp` 的语言解析回调调用，
  /// 保证通知等后台场景使用的语言与界面一致。
  void syncSystemLocale(Iterable<Locale>? platformLocales) {
    if (!state.isSystem) return;
    AppL10n.sync(LocaleResolver.resolve(platformLocales));
  }

  void _syncGlobal(AppLocalePreference preference) {
    AppL10n.sync(
      LocaleResolver.effectiveLocale(
        preference: preference,
        platformLocales: WidgetsBinding.instance.platformDispatcher.locales,
      ),
    );
  }
}

final NotifierProvider<LocalePreferenceNotifier, AppLocalePreference>
localePreferenceProvider =
    NotifierProvider<LocalePreferenceNotifier, AppLocalePreference>(
      LocalePreferenceNotifier.new,
    );

/// 手动指定语言时的 Locale；跟随系统时为 null（交给 Flutter 解析系统语言）。
final Provider<Locale?> manualLocaleProvider = Provider<Locale?>((ref) {
  return ref.watch(localePreferenceProvider).locale;
});
