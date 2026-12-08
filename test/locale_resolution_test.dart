import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zodiac/app/providers/core_providers.dart';
import 'package:zodiac/app/providers/locale_providers.dart';
import 'package:zodiac/core/constants/storage_keys.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/core/localization/app_locale.dart';
import 'package:zodiac/core/localization/locale_resolver.dart';
import 'package:zodiac/core/services/storage_service.dart';
import 'package:zodiac/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// V3.4.0：系统语言解析与语言偏好持久化。
void main() {
  // LocalePreferenceNotifier 需要读平台语言列表，必须先初始化 binding。
  TestWidgetsFlutterBinding.ensureInitialized();

  group('系统语言解析', () {
    Locale resolve(List<Locale>? locales) => LocaleResolver.resolve(locales);

    test('英文地区语言解析为英文', () {
      expect(resolve(<Locale>[const Locale('en', 'US')]), const Locale('en'));
      expect(resolve(<Locale>[const Locale('en', 'GB')]), const Locale('en'));
    });

    test('简体中文各种写法都解析为中文', () {
      expect(resolve(<Locale>[const Locale('zh', 'CN')]), const Locale('zh'));
      expect(
        resolve(<Locale>[
          const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'CN',
          ),
        ]),
        const Locale('zh'),
      );
      expect(resolve(<Locale>[const Locale('zh', 'SG')]), const Locale('zh'));
    });

    test('繁体中文回退到简体中文（本次明确策略）', () {
      expect(resolve(<Locale>[const Locale('zh', 'TW')]), const Locale('zh'));
      expect(resolve(<Locale>[const Locale('zh', 'HK')]), const Locale('zh'));
    });

    test('未支持语言回退英文', () {
      expect(resolve(<Locale>[const Locale('ja', 'JP')]), const Locale('en'));
      expect(resolve(<Locale>[const Locale('ko', 'KR')]), const Locale('en'));
      expect(resolve(<Locale>[const Locale('fr', 'FR')]), const Locale('en'));
      expect(resolve(const <Locale>[]), const Locale('en'));
      expect(resolve(null), const Locale('en'));
    });

    test('按系统语言优先级匹配，而不是只看第一项', () {
      expect(
        resolve(<Locale>[const Locale('ja', 'JP'), const Locale('zh', 'CN')]),
        const Locale('zh'),
      );
      expect(
        resolve(<Locale>[const Locale('fr', 'FR'), const Locale('en', 'US')]),
        const Locale('en'),
      );
    });

    test('手动选择优先于系统语言', () {
      expect(
        LocaleResolver.effectiveLocale(
          preference: AppLocalePreference.english,
          platformLocales: <Locale>[const Locale('zh', 'CN')],
        ),
        const Locale('en'),
      );
      expect(
        LocaleResolver.effectiveLocale(
          preference: AppLocalePreference.system,
          platformLocales: <Locale>[const Locale('zh', 'CN')],
        ),
        const Locale('zh'),
      );
    });
  });

  group('语言偏好持久化标识', () {
    test('默认值与合法值', () {
      expect(AppLocalePreference.fromWire(null), AppLocalePreference.system);
      expect(
        AppLocalePreference.fromWire('system'),
        AppLocalePreference.system,
      );
      expect(AppLocalePreference.fromWire('en'), AppLocalePreference.english);
      expect(AppLocalePreference.fromWire('zh'), AppLocalePreference.chinese);
    });

    test('兼容带地区/脚本的等价写法与脏数据', () {
      expect(
        AppLocalePreference.fromWire('en_US'),
        AppLocalePreference.english,
      );
      expect(
        AppLocalePreference.fromWire('zh_Hans'),
        AppLocalePreference.chinese,
      );
      expect(
        AppLocalePreference.fromWire('zh-Hans-CN'),
        AppLocalePreference.chinese,
      );
      // 无法识别的值回到跟随系统，避免界面被锁死在未知语言。
      expect(
        AppLocalePreference.fromWire('klingon'),
        AppLocalePreference.system,
      );
    });

    test('持久化标识稳定，不随显示名称变化', () {
      expect(AppLocalePreference.system.wire, 'system');
      expect(AppLocalePreference.english.wire, 'en');
      expect(AppLocalePreference.chinese.wire, 'zh');
    });
  });

  group('语言偏好 Provider', () {
    test('默认跟随系统，切换后写入配置并保持', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final storage = await StorageService.create();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      expect(
        container.read(localePreferenceProvider),
        AppLocalePreference.system,
      );
      expect(container.read(manualLocaleProvider), isNull);

      await container
          .read(localePreferenceProvider.notifier)
          .set(AppLocalePreference.english);
      expect(container.read(manualLocaleProvider), const Locale('en'));
      expect(
        storage.getString(StorageKeys.appLocale),
        AppLocalePreference.english.wire,
      );
      // 生效语言同步给无 BuildContext 的通知链路。
      expect(AppL10n.locale, const Locale('en'));

      // 重建容器模拟应用重启：偏好被保留。
      final restarted = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(restarted.dispose);
      expect(
        restarted.read(localePreferenceProvider),
        AppLocalePreference.english,
      );
    });

    test('切回跟随系统后清除手动覆盖', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.appLocale: 'zh',
      });
      final storage = await StorageService.create();
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      expect(container.read(manualLocaleProvider), const Locale('zh'));
      await container
          .read(localePreferenceProvider.notifier)
          .set(AppLocalePreference.system);
      expect(container.read(manualLocaleProvider), isNull);
      expect(
        storage.getString(StorageKeys.appLocale),
        AppLocalePreference.system.wire,
      );
    });
  });

  test('生成资源只声明受支持的语言', () {
    expect(AppLocalizations.supportedLocales, <Locale>[
      const Locale('en'),
      const Locale('zh'),
    ]);
  });
}
