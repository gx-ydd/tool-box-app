import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_strings.dart';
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

/// 设置页：主题、通知权限、AI 配置与数据概览。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final notificationStatus = ref.watch(notificationStatusProvider);
    final config = ref.watch(aiConfigRepositoryProvider).load();

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: <Widget>[
          const _SectionLabel(AppStrings.appearance),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    AppStrings.themeMode,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SegmentedButton<ThemeMode>(
                    segments: const <ButtonSegment<ThemeMode>>[
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        label: Text(AppStrings.themeSystem),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        label: Text(AppStrings.themeLight),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        label: Text(AppStrings.themeDark),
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
          const _SectionLabel(AppStrings.notificationSettings),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(
                    notificationStatus.value?.granted ?? false
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  title: const Text(AppStrings.notificationPermission),
                  subtitle: Text(_permissionText(notificationStatus.value)),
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
                        granted ? '通知权限已开启' : '未获得通知权限，请到系统设置中手动开启',
                        isError: !granted,
                      );
                    },
                    child: const Text('申请'),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.health_and_safety_outlined),
                  title: const Text('提醒健康检查'),
                  subtitle: const Text('权限、精确闹钟、调度数量与异常记录'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.notificationHealth),
                ),
                if (PlatformUtils.isAndroid)
                  ListTile(
                    leading: const Icon(Icons.alarm_on_outlined),
                    title: const Text('精确闹钟'),
                    subtitle: Text(
                      (notificationStatus.value?.exactAlarmAllowed ?? false)
                          ? '已允许精确提醒'
                          : AppStrings.exactAlarmDenied,
                    ),
                    trailing:
                        (notificationStatus.value?.exactAlarmAllowed ?? false)
                        ? const Text('已授权')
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
                            child: const Text('去设置'),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('任务分类'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.category_outlined),
              title: const Text('任务分类管理'),
              subtitle: const Text('维护分类、图标与默认提醒策略'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.categories),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('IT 资产'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text(AppStrings.assetsTitle),
              subtitle: const Text('拍照识别资产、管理到期时间与续费提醒'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.assets),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel(AppStrings.aiService),
          Card(
            child: ListTile(
              leading: const Icon(Icons.smart_toy_outlined),
              title: const Text(AppStrings.aiSettingsTitle),
              subtitle: Text(
                config.isConfigured
                    ? '${config.name} · ${config.model}'
                    : AppStrings.assistantNotConfigured,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(RoutePath.aiSettings),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('安全与备份'),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.shield_outlined),
                  title: const Text('虚拟 MFA 身份验证器'),
                  subtitle: const Text('标准 TOTP 验证码，密钥保存在系统安全存储'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.mfa),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('验证器加密备份'),
                  subtitle: const Text('独立加密文件，不包含在普通备份中'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.mfaBackup),
                ),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('数据备份与恢复'),
                  subtitle: const Text('任务、资产、知识库、聊天记录与工具偏好'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(RoutePath.backup),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('工作台与知识库'),
          const _WorkspaceSettingsCard(),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel(AppStrings.dataStats),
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
                          label: AppStrings.totalTasks,
                          value: value == null ? '-' : '${value.total}',
                        ),
                      ),
                      Expanded(
                        child: _StatColumn(
                          label: AppStrings.activeTasks,
                          value: value == null ? '-' : '${value.active}',
                        ),
                      ),
                      Expanded(
                        child: _StatColumn(
                          label: AppStrings.todayPending,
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
          const _SectionLabel('存储空间'),
          const StorageUsageSection(),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel(AppStrings.about),
          Card(
            child: Column(
              children: <Widget>[
                const ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text(AppStrings.appName),
                  subtitle: Text(
                    '${AppStrings.appEnglishName} · ${AppStrings.appSlogan}',
                  ),
                ),
                const ListTile(
                  leading: Icon(Icons.description_outlined),
                  title: Text('应用简介'),
                  subtitle: Text(AppStrings.appDescription),
                ),
                ListTile(
                  leading: const Icon(Icons.tag_rounded),
                  title: const Text(AppStrings.version),
                  trailing: const Text(AppConstants.appVersion),
                ),
                const ListTile(
                  leading: Icon(Icons.lock_outline_rounded),
                  title: Text('数据存储'),
                  subtitle: Text('任务与聊天记录保存在本机 SQLite，API Key 保存在系统安全存储'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _permissionText(NotificationPermissionStatus? status) {
    if (status == null) return '正在检查…';
    if (!status.platformSupported) return '当前平台不支持本地通知';
    if (!status.granted) return AppStrings.notificationNotGranted;
    if (!status.exactAlarmAllowed) {
      return '${AppStrings.notificationGranted}，${AppStrings.exactAlarmDenied}';
    }
    return AppStrings.notificationGranted;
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
    final settings = ref.watch(appSettingsServiceProvider);
    final indexMode = ref.watch(knowledgeSearchServiceProvider).indexMode;
    return Card(
      child: Column(
        children: <Widget>[
          SwitchListTile(
            secondary: const Icon(Icons.dashboard_outlined),
            title: const Text('显示运维概览'),
            subtitle: const Text('今日待办、逾期与资产到期统计'),
            value: settings.workspaceShowOverview,
            onChanged: (value) async {
              await settings.setWorkspaceShowOverview(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.star_outline_rounded),
            title: const Text('显示常用功能'),
            value: settings.workspaceShowFavorites,
            onChanged: (value) async {
              await settings.setWorkspaceShowFavorites(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.history_rounded),
            title: const Text('显示最近使用'),
            value: settings.workspaceShowRecentTools,
            onChanged: (value) async {
              await settings.setWorkspaceShowRecentTools(value);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_outlined),
            title: const Text('启用全局 AI 悬浮入口'),
            subtitle: const Text('敏感页面会自动隐藏入口'),
            value: settings.aiFloatingEnabled,
            onChanged: (value) async {
              await settings.setAiFloatingEnabled(value);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            leading: const Icon(Icons.history_edu_outlined),
            title: const Text('知识版本保留数量'),
            subtitle: Text('保留最近 ${settings.knowledgeVersionRetention} 个正式版本'),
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
            title: const Text('知识全文检索'),
            subtitle: Text(indexMode),
          ),
        ],
      ),
    );
  }
}
