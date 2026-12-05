import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/registry/feature_descriptor.dart';
import '../../../../core/registry/feature_registry.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../providers/workspace_providers.dart';
import '../widgets/feature_icon.dart';

/// Tab 1：运维工作台。
///
/// 负责数据概览与功能入口，不承载复杂业务操作。
/// 所有模块来自 [FeatureRegistry]，新增工具无需修改本页面。
class WorkspacePage extends ConsumerStatefulWidget {
  const WorkspacePage({super.key});

  @override
  ConsumerState<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends ConsumerState<WorkspacePage> {
  Future<void> _refresh() async {
    ref.invalidate(workspaceOverviewProvider);
    ref.invalidate(workspaceFavoritesProvider);
    ref.invalidate(workspaceRecentProvider);
    ref.invalidate(workspaceGroupsProvider);
    await ref.read(workspaceOverviewProvider.future);
  }

  Future<void> _openFeature(FeatureDescriptor descriptor) async {
    // 记录使用（只统计次数，不记录任何输入内容）。
    await ref
        .read(toolPreferenceServiceProvider)
        .recordUsage(descriptor.moduleId);
    if (!mounted) return;
    final route = descriptor.route;
    if (route == RoutePath.pending ||
        route == RoutePath.knowledge ||
        route == RoutePath.workspace) {
      context.go(route);
      return;
    }
    await context.push(route);
    if (!mounted) return;
    await _refresh();
  }

  Future<void> _showFeatureMenu(FeatureEntry entry) async {
    final theme = Theme.of(context);
    final descriptor = entry.descriptor;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(descriptor.name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    descriptor.description,
                    style: theme.textTheme.bodySmall,
                  ),
                  if (descriptor.isSensitive) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      '敏感功能：不读取、不记录、不发送给 AI',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (descriptor.supportsFavorite)
              ListTile(
                leading: Icon(
                  entry.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                ),
                title: Text(entry.isFavorite ? '取消收藏' : '加入常用'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  try {
                    await ref
                        .read(toolPreferenceServiceProvider)
                        .toggleFavorite(descriptor.moduleId);
                    await _refresh();
                  } on AppException catch (error) {
                    if (mounted) {
                      showAppSnack(context, error.message, isError: true);
                    }
                  }
                },
              ),
            if (!descriptor.isCore)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('从工作台隐藏'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await ref
                      .read(toolPreferenceServiceProvider)
                      .setHidden(descriptor.moduleId, true);
                  await _refresh();
                },
              ),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('打开'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openFeature(descriptor);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reorderFavorites(
    List<FeatureEntry> favorites,
    int from,
    int to,
  ) async {
    final ids = favorites.map((item) => item.moduleId).toList();
    final item = ids.removeAt(from);
    // onReorderItem 已按「移除后」的下标计算，直接插入即可。
    ids.insert(to.clamp(0, ids.length), item);
    try {
      await ref.read(toolPreferenceServiceProvider).reorderFavorites(ids);
      await _refresh();
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _search() async {
    final entries = await ref.read(workspaceEntriesProvider.future);
    if (!mounted) return;
    final selected = await showSearch<FeatureDescriptor?>(
      context: context,
      delegate: _FeatureSearchDelegate(entries: entries),
    );
    if (selected != null) {
      await _openFeature(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overview = ref.watch(workspaceOverviewProvider);
    final favorites = ref.watch(workspaceFavoritesProvider);
    final recent = ref.watch(workspaceRecentProvider);
    final groups = ref.watch(workspaceGroupsProvider);
    final settings = ref.watch(appSettingsServiceProvider);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.appName),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索功能',
            onPressed: _search,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: AppStrings.settings,
            onPressed: () async {
              await context.push(RoutePath.settings);
              await _refresh();
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            120,
          ),
          children: <Widget>[
            Text(
              '${DateTimeUtils.formatDate(now)}  ${DateTimeUtils.weekdayLabel(now.weekday)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(_greeting(now.hour), style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            if (settings.workspaceShowOverview) ...<Widget>[
              overview.when(
                data: (value) => _OverviewGrid(overview: value),
                loading: () =>
                    const SizedBox(height: 120, child: LoadingView()),
                error: (error, _) => ErrorState(
                  message: '概览加载失败',
                  onRetry: () => ref.invalidate(workspaceOverviewProvider),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            if (settings.workspaceShowFavorites) ...<Widget>[
              _SectionHeader(
                title: '常用功能',
                subtitle: '长按可取消收藏或拖动调整顺序',
                trailing: TextButton(
                  onPressed: () => _openFeature(
                    FeatureRegistry.find(FeatureRegistry.mfaAuthenticator)!,
                  ),
                  child: const Text('MFA'),
                ),
              ),
              favorites.when(
                data: (entries) => entries.isEmpty
                    ? _EmptyHint(text: '长按下方任意功能，选择「加入常用」，最多 ${8} 个')
                    : SizedBox(
                        height: 92,
                        child: ReorderableListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: entries.length,
                          onReorderItem: (from, to) =>
                              _reorderFavorites(entries, from, to),
                          itemBuilder: (context, index) {
                            final entry = entries[index];
                            return Padding(
                              key: ValueKey<String>(entry.moduleId),
                              padding: const EdgeInsets.only(
                                right: AppSpacing.sm,
                              ),
                              child: SizedBox(
                                width: 96,
                                child: FeatureTile(
                                  entry: entry,
                                  compact: true,
                                  onTap: () => _openFeature(entry.descriptor),
                                  onLongPress: () => _showFeatureMenu(entry),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                loading: () => const SizedBox(height: 92, child: LoadingView()),
                error: (error, _) => Text('加载失败：$error'),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (settings.workspaceShowRecentTools) ...<Widget>[
              recent.when(
                data: (entries) => entries.isEmpty
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const _SectionHeader(title: '最近使用'),
                          SizedBox(
                            height: 70,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: entries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                return ActionChip(
                                  avatar: Icon(
                                    featureIconOf(entry.descriptor.iconKey),
                                    size: 16,
                                  ),
                                  label: Text(entry.descriptor.name),
                                  onPressed: () =>
                                      _openFeature(entry.descriptor),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                      ),
                loading: () => const SizedBox.shrink(),
                error: (error, _) => const SizedBox.shrink(),
              ),
            ],
            groups.when(
              data: (value) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final group in FeatureGroup.values) ...<Widget>[
                    if ((value[group] ?? const <FeatureEntry>[]).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            _SectionHeader(title: group.label),
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 3,
                                    crossAxisSpacing: AppSpacing.sm,
                                    mainAxisSpacing: AppSpacing.sm,
                                    childAspectRatio: 1.15,
                                  ),
                              itemCount: value[group]!.length,
                              itemBuilder: (context, index) {
                                final entry = value[group]![index];
                                return FeatureTile(
                                  entry: entry,
                                  onTap: () => _openFeature(entry.descriptor),
                                  onLongPress: () => _showFeatureMenu(entry),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
              loading: () => const SizedBox(height: 200, child: LoadingView()),
              error: (error, _) => ErrorState(
                message: '功能加载失败：$error',
                onRetry: () => ref.invalidate(workspaceGroupsProvider),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                TextButton.icon(
                  onPressed: () => _openFeature(
                    FeatureRegistry.find(FeatureRegistry.businessBackup)!,
                  ),
                  icon: const Icon(Icons.backup_outlined, size: 16),
                  label: const Text('备份与恢复'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final confirmed = await showConfirmDialog(
                      context,
                      title: '恢复默认布局',
                      message: '将清除自定义收藏、排序与隐藏设置，功能本身不受影响。',
                      confirmText: '恢复默认',
                    );
                    if (!confirmed) return;
                    await ref.read(toolPreferenceServiceProvider).resetLayout();
                    await _refresh();
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('恢复默认布局'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _greeting(int hour) {
    if (hour < 6) return '夜深了，注意休息';
    if (hour < 12) return '早上好，今天也保持系统稳定';
    if (hour < 18) return '下午好，记得处理待办';
    return '晚上好，适合做一次巡检总结';
  }
}

class _OverviewGrid extends StatelessWidget {
  const _OverviewGrid({required this.overview});

  final WorkspaceOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget card(
      String label,
      int value,
      IconData icon,
      Color color,
      VoidCallback onTap,
    ) {
      return InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, size: 18, color: color),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '$value',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: AppSpacing.sm,
      mainAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1.75,
      children: <Widget>[
        card(
          '今日待处理',
          overview.pendingToday,
          Icons.today_outlined,
          theme.colorScheme.primary,
          () => context.go(RoutePath.pending),
        ),
        card(
          '已逾期',
          overview.overdue,
          Icons.warning_amber_rounded,
          theme.colorScheme.error,
          () => context.go(RoutePath.pending),
        ),
        card(
          'IT 资产',
          overview.assetTotal,
          Icons.inventory_2_outlined,
          Colors.teal,
          () => context.push(RoutePath.assets),
        ),
        card(
          '30 天内到期',
          overview.assetExpiringSoon,
          Icons.event_busy_outlined,
          Colors.orange,
          () => context.push(RoutePath.assets),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.titleSmall),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 全局功能搜索。
class _FeatureSearchDelegate extends SearchDelegate<FeatureDescriptor?> {
  _FeatureSearchDelegate({required this.entries});

  final List<FeatureEntry> entries;

  @override
  List<Widget> buildActions(BuildContext context) => <Widget>[
    if (query.isNotEmpty)
      IconButton(
        onPressed: () => query = '',
        icon: const Icon(Icons.close_rounded),
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back_rounded),
  );

  List<FeatureEntry> get _results {
    final keyword = query.trim().toLowerCase();
    if (keyword.isEmpty) return entries;
    return entries
        .where((entry) {
          final descriptor = entry.descriptor;
          return descriptor.name.toLowerCase().contains(keyword) ||
              descriptor.description.toLowerCase().contains(keyword) ||
              descriptor.keywords.any(
                (word) => word.toLowerCase().contains(keyword),
              );
        })
        .toList(growable: false);
  }

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final results = _results;
    if (results.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: '没有匹配的功能',
        message: '试试「证书」「备份」「JSON」等关键词',
      );
    }
    return ListView(
      children: <Widget>[
        for (final entry in results)
          ListTile(
            leading: Icon(featureIconOf(entry.descriptor.iconKey)),
            title: Text(entry.descriptor.name),
            subtitle: Text(entry.descriptor.description),
            trailing: entry.descriptor.requiresNetwork
                ? const Icon(Icons.wifi_rounded, size: 16)
                : null,
            onTap: () => close(context, entry.descriptor),
          ),
      ],
    );
  }
}
