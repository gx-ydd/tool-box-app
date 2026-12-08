import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/localization/app_l10n.dart';
import '../core/localization/l10n_context.dart';
import '../core/localization/locale_resolver.dart';
import '../core/utils/date_time_utils.dart';
import '../features/settings/presentation/providers/settings_providers.dart';
import '../l10n/generated/app_localizations.dart';
import 'presentation/notification_coordinator.dart';
import 'providers/locale_providers.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

/// 应用根组件。
///
/// 国际化接入点：
/// - `locale` 只在用户手动选择语言时传值，跟随系统时传 null，
///   由 [LocaleResolver] 按系统语言顺序解析；
/// - 解析结果同时写入 [AppL10n]，保证本地通知等无 `BuildContext`
///   的后台场景与界面语言一致；
/// - 语言变化只重建 `Localizations` 子树，不重建数据库/Provider。
class ZodiacApp extends ConsumerWidget {
  const ZodiacApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final manualLocale = ref.watch(manualLocaleProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      locale: manualLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      localeListResolutionCallback: (locales, supported) {
        if (manualLocale != null) {
          AppL10n.sync(manualLocale);
          return manualLocale;
        }
        final resolved = LocaleResolver.resolve(locales);
        AppL10n.sync(resolved);
        ref.read(localePreferenceProvider.notifier).syncSystemLocale(locales);
        return resolved;
      },
      onGenerateTitle: (context) => context.l10n.appName,
      builder: (context, child) {
        // 12/24 小时制跟随系统设置（不是按语言硬编码）。
        final alwaysUse24Hour = MediaQuery.maybeOf(
          context,
        )?.alwaysUse24HourFormat;
        if (alwaysUse24Hour != null) {
          DateTimeUtils.use24HourFormat = alwaysUse24Hour;
        }
        return NotificationCoordinator(child: child ?? const SizedBox.shrink());
      },
    );
  }
}

/// 初始化失败时的兜底界面，避免直接白屏。
///
/// 此时配置存储可能不可用，因此不回读语言偏好，直接按系统语言渲染，
/// 保证「应用起不来」时用户仍能看到自己能读懂的提示。
class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: LocaleResolver.resolve(
        WidgetsBinding.instance.platformDispatcher.locales,
      ),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) {
          final l10n = context.l10n;
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.error_outline_rounded, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      l10n.errorBootstrapFailed,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    Text(
                      l10n.errorBootstrapMessage,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
