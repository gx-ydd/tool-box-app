import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/platform_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../providers/settings_providers.dart';
import '../widgets/storage_usage_section.dart';

/// 本地数据统计。
final FutureProvider<({int total, int active, int pending})> dataStatsProvider =
    FutureProvider<({int total, int active, int pending})>((ref) async {
      final repository = ref.watch(taskRepositoryProvider);
      final total = await repository.countAll();
      final active = (await repository.activeDefinitions()).length;
      final stats = await repository.stats();
      return (total: total, active: active, pending: stats.pendingToday);
    });

/// 设置页：语言、主题、通知权限、AI 配置与数据概览。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final themeMode = ref.watch(themeModeProvider);
    final notificationStatus = ref.watch(notificationStatusProvider);
    final config = ref.watch(aiConfigRepositoryProvider).load();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: <Widget>[
          _SectionLabel(l10n.settingsLanguage),
          const _LanguageCard(),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsAppearance),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.settingsThemeMode,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SegmentedButton<ThemeMode>(
                    segments: <ButtonSegment<ThemeMode>>[
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text(l10n.settingsThemeSystem),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text(l10n.settingsThemeLight),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text(l10n.settingsThemeDark),
                      ),
                    ],
                    selected: <ThemeMode>{themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) => ref
                        .read(themeModeProvider.notifier)
                        .setMode(selection.first),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsNotifications),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(
                    notificationStatus.value?.granted ?? false
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  title: Text(l10n.settingsNotificationPermission),
                  subtitle: Text(
                    _permissionText(context, notificationStatus.value),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final service = ref.read(notificationServiceProvider);
                      final granted = await service.requestPermission();
                      ref.invalidate(notificationStatusProvider);
                      if (!context.mounted) return;
                      if (!granted) {
                        await service.requestExactAlarmPermission();
                      }
                      if (!context.mounted) return;
                      showAppSnack(
                        context,
                        granted
                            ? context.l10n.settingsNotificationGrantedTip
                            : context.l10n.settingsNotificationDeniedTip,
                        isError: !granted,
                      );
                    },
                    child: Text(l10n.commonApply),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.health_and_safety_outlined),
                  title: Text(l10n.settingsNotificationHealth),
                  subtitle: Text(l10n.settingsNotificationHealthSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.notificationHealth),
                ),
                if (PlatformUtils.isAndroid)
                  ListTile(
                    leading: const Icon(Icons.alarm_on_outlined),
                    title: Text(l10n.settingsExactAlarm),
                    subtitle: Text(
                      (notificationStatus.value?.exactAlarmAllowed ?? false)
                          ? l10n.settingsExactAlarmAllowed
                          : l10n.settingsExactAlarmDenied,
                    ),
                    trailing:
                        (notificationStatus.value?.exactAlarmAllowed ?? false)
                        ? Text(l10n.commonGranted)
                        : TextButton(
                            onPressed: () async {
                              final result = await ref
                                  .read(notificationServiceProvider)
                                  .requestExactAlarmPermission();
                              ref.invalidate(notificationStatusProvider);
                              if (!context.mounted) return;
                              showAppSnack(
                                context,
                                result.message,
                                isError:
                                    result.outcome ==
                                    ExactAlarmRequestOutcome.failed,
                              );
                            },
                            child: Text(l10n.commonGoToSettings),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsTaskCategories),
          Card(
            child: ListTile(
              leading: const Icon(Icons.category_outlined),
              title: Text(l10n.categoryManageTitle),
              subtitle: Text(l10n.settingsTaskCategoriesSubtitle),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.categories),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsAssets),
          Card(
            child: ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(l10n.assetListTitle),
              subtitle: Text(l10n.settingsAssetsSubtitle),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.assets),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsAiService),
          Card(
            child: ListTile(
              leading: const Icon(Icons.smart_toy_outlined),
              title: Text(l10n.aiSettingsTitle),
              subtitle: Text(
                config.isConfigured
                    ? '${config.name} · ${config.model}'
                    : l10n.aiNotConfigured,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.aiSettings),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsSecurityBackup),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: Text(l10n.settingsMfa),
                  subtitle: Text(l10n.settingsMfaSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.mfa),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: Text(l10n.settingsMfaBackup),
                  subtitle: Text(l10n.settingsMfaBackupSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.mfaBackup),
                ),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: Text(l10n.settingsDataBackup),
                  subtitle: Text(l10n.settingsDataBackupSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.backup),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsWorkspaceKnowledge),
          const _WorkspaceSettingsCard(),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsDataStats),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Consumer(
                builder: (context, ref, child) {
                  final stats = ref.watch(dataStatsProvider);
                  final value = stats.value;
                  return Row(
                    children: <Widget>[
                      Expanded(
                        child: _StatColumn(
                          label: l10n.settingsStatTotalTasks,
                          value: value == null ? '-' : '${value.total}',
                        ),
                      ),
                      Expanded(
                        child: _StatColumn(
                          label: l10n.settingsStatActiveTasks,
                          value: value == null ? '-' : '${value.active}',
                        ),
                      ),
                      Expanded(
                        child: _StatColumn(
                          label: l10n.settingsStatPendingToday,
                          value: value == null ? '-' : '${value.pending}',
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsStorage),
          const StorageUsageSection(),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.settingsAbout),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(l10n.appName),
                  subtitle: Text(l10n.appAboutLine),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l10n.settingsAppIntro),
                  subtitle: Text(l10n.appDescription),
                ),
                ListTile(
                  leading: const Icon(Icons.tag_rounded),
                  title: Text(l10n.settingsVersion),
                  trailing: Text(AppConstants.appVersion),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: Text(l10n.settingsDataStorage),
                  subtitle: Text(l10n.settingsDataStorageSubtitle),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _permissionText(
    BuildContext context,
    NotificationPermissionStatus? status,
  ) {
    final l10n = context.l10n;
    if (status == null) return l10n.settingsNotificationChecking;
    if (!status.platformSupported) return l10n.settingsNotificationUnsupported;
    if (!status.granted) return l10n.commonNotGranted;
    if (!status.exactAlarmAllowed) {
      return '${l10n.commonGranted}, ${l10n.settingsExactAlarmDenied}';
    }
    return l10n.commonGranted;
  }
}

/// 语言设置：跟随系统 / 简体中文 / English。
///
/// 切换立即生效：只更新语言偏好，`MaterialApp` 会按新语言重建
/// `Localizations` 子树；不重建数据库、不清空页面状态、不重排通知。
class _LanguageCard extends ConsumerWidget {
  const _LanguageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final preference = ref.watch(localePreferenceProvider);

    return Card(
      child: Column(
        children: <Widget>[
          for (final option in AppLocalePreference.values)
            ListTile(
              leading: Icon(
                option.isSystem
                    ? Icons.phone_iphone_rounded
                    : Icons.translate_rounded,
              ),
              title: Text(switch (option) {
                AppLocalePreference.system => l10n.settingsLanguageSystem,
                AppLocalePreference.chinese => l10n.languageChineseSimplified,
                AppLocalePreference.english => l10n.languageEnglish,
              }),
              subtitle: option.isSystem
                  ? Text(l10n.settingsLanguageSubtitle)
                  : null,
              trailing: option == preference
                  ? Icon(
                      Icons.check_circle_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () =>
                  ref.read(localePreferenceProvider.notifier).set(option),
            ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// 工作台与知识库显示偏好。
class _WorkspaceSettingsCard extends ConsumerStatefulWidget {
  const _WorkspaceSettingsCard();

  @override
  ConsumerState<_WorkspaceSettingsCard> createState() =>
      _WorkspaceSettingsCardState();
}

class _WorkspaceSettingsCardState
    extends ConsumerState<_WorkspaceSettingsCard> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final settings = ref.watch(appSettingsServiceProvider);
    final indexMode = ref.watch(knowledgeSearchServiceProvider).indexMode;
    return Card(
      child: Column(
        children: <Widget>[
          SwitchListTile(
            secondary: const Icon(Icons.dashboard_outlined),
            title: Text(l10n.settingsWorkspaceOverview),
            subtitle: Text(l10n.settingsWorkspaceOverviewSubtitle),
            value: settings.workspaceShowOverview,
            onChanged: (value) async {
              await settings.setWorkspaceShowOverview(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.star_outline_rounded),
            title: Text(l10n.settingsWorkspaceFavorites),
            value: settings.workspaceShowFavorites,
            onChanged: (value) async {
              await settings.setWorkspaceShowFavorites(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.history_rounded),
            title: Text(l10n.settingsWorkspaceRecent),
            value: settings.workspaceShowRecentTools,
            onChanged: (value) async {
              await settings.setWorkspaceShowRecentTools(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title: Text(l10n.settingsAiFloating),
            subtitle: Text(l10n.settingsAiFloatingSubtitle),
            value: settings.aiFloatingEnabled,
            onChanged: (value) async {
              await settings.setAiFloatingEnabled(value);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            leading: const Icon(Icons.history_edu_outlined),
            title: Text(l10n.settingsKnowledgeVersionRetention),
            subtitle: Text(
              l10n.settingsKnowledgeVersionRetentionSubtitle(
                settings.knowledgeVersionRetention,
              ),
            ),
            trailing: DropdownButton<int>(
              value: settings.knowledgeVersionRetention,
              items: const <int>[10, 20, 30, 50]
                  .map(
                    (value) => DropdownMenuItem<int>(
                      value: value,
                      child: Text('$value'),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null) return;
                await settings.setKnowledgeVersionRetention(value);
                if (mounted) setState(() {});
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.search_rounded),
            title: Text(l10n.settingsKnowledgeFullTextSearch),
            subtitle: Text(indexMode),
          ),
        ],
      ),
    );
  }
}
