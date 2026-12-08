import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/data/models/task_instance.dart';
import '../../../tasks/data/models/task_query.dart';
import '../../../tasks/domain/services/task_grouping_service.dart';
import '../../../tasks/presentation/providers/task_list_providers.dart';
import '../../../tasks/presentation/widgets/task_actions.dart';
import '../../../tasks/presentation/widgets/task_card.dart';

/// Tab 1：待处理任务。
///
/// 按「提醒时间所在自然日」分组展示，支持分组折叠、全部展开/折叠、
/// 下拉刷新、右上角刷新与分页加载。
class PendingTasksPage extends ConsumerStatefulWidget {
  const PendingTasksPage({super.key});

  @override
  ConsumerState<PendingTasksPage> createState() => _PendingTasksPageState();
}

class _PendingTasksPageState extends ConsumerState<PendingTasksPage> {
  /// 用户手动指定的展开状态，键为 `yyyy-MM-dd`；未指定时使用默认规则。
  final Map<String, bool> _expandedOverrides = <String, bool>{};

  bool _isExpanded(TaskDateGroup group) =>
      _expandedOverrides[group.key] ?? group.defaultExpanded;

  void _toggle(TaskDateGroup group) {
    setState(() {
      _expandedOverrides[group.key] = !_isExpanded(group);
    });
  }

  void _expandAll(List<TaskDateGroup> groups, bool expanded) {
    setState(() {
      for (final group in groups) {
        _expandedOverrides[group.key] = expanded;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(pendingTasksProvider);
    final categories =
        ref.watch(taskCategoriesProvider).value ?? const <TaskCategory>[];
    final categoryMap = <String, TaskCategory>{
      for (final category in categories) category.id: category,
    };
    final notifier = ref.read(pendingTasksProvider.notifier);
    final refreshing =
        state.isRefreshing || (state.isLoading && !state.isEmpty);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.pendingTasksTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.commonRefresh,
            onPressed: refreshing
                ? null
                : () => notifier.refresh(silent: true, syncReminders: true),
            icon: refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: l10n.assetListTitle,
            onPressed: () => context.push(RoutePath.assets),
            icon: const Icon(Icons.inventory_2_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: l10n.commonMore,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) async {
              final route = switch (value) {
                'all' => RoutePath.allTasks,
                'calendar' => RoutePath.calendar,
                'categories' => RoutePath.categories,
                _ => RoutePath.backup,
              };
              await context.push(route);
            },
            itemBuilder: (context) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'all',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.list_alt_rounded),
                  title: Text(l10n.featureAllTasksName),
                ),
              ),
              PopupMenuItem<String>(
                value: 'calendar',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: Text(l10n.featureCalendarName),
                ),
              ),
              PopupMenuItem<String>(
                value: 'categories',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.category_outlined),
                  title: Text(l10n.settingsTaskCategories),
                ),
              ),
              PopupMenuItem<String>(
                value: 'backup',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.backup_outlined),
                  title: Text(l10n.settingsDataBackup),
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: () => context.push(RoutePath.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(RoutePath.taskNew),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.taskAddTask),
      ),
      body: RefreshIndicator(
        onRefresh: () => notifier.refresh(silent: true, syncReminders: true),
        child: _buildBody(context, state, categoryMap, notifier),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    PendingTasksState state,
    Map<String, TaskCategory> categories,
    PendingTasksNotifier notifier,
  ) {
    if (state.isLoading && state.groups.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          const SizedBox(height: 160),
          LoadingView(message: context.l10n.pendingLoading),
        ],
      );
    }

    if (state.errorMessage != null && state.groups.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          const SizedBox(height: 120),
          ErrorState(
            message: state.errorMessage!,
            onRetry: () => notifier.refresh(),
          ),
        ],
      );
    }

    // 扁平化行数据，交给 ListView.builder 懒加载，避免一次性构建全部卡片。
    final rows = <Object>[
      _TodayHeader(stats: state.stats),
      const _NotificationBanner(),
      _SectionHeaderRow(
        onExpandAll: () => _expandAll(state.groups, true),
        onCollapseAll: () => _expandAll(state.groups, false),
      ),
      if (state.groups.isEmpty)
        EmptyState(
          icon: Icons.task_alt_rounded,
          title: context.l10n.pendingEmptyTitle,
          message: context.l10n.pendingEmptyMessage,
        )
      else
        for (final group in state.groups) ...<Object>[
          group,
          if (_isExpanded(group)) ...group.tasks,
        ],
      _PendingListFooter(
        hasMore: state.hasMore,
        isLoadingMore: state.isLoadingMore,
        onLoadMore: notifier.loadMore,
      ),
    ];

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        96,
      ),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        if (row is TaskDateGroup) {
          return _DateGroupHeader(
            key: ValueKey<String>('group-${row.key}'),
            group: row,
            expanded: _isExpanded(row),
            onTap: () => _toggle(row),
          );
        }
        if (row is TaskInstance) {
          return Padding(
            key: ValueKey<String>('task-${row.id}'),
            padding: const EdgeInsets.only(
              left: AppSpacing.md,
              bottom: AppSpacing.md,
            ),
            child: TaskCard(
              instance: row,
              category: categories[row.categoryId],
              showDate: false,
              onTap: () => context.push(RoutePath.taskDetailOf(row.id)),
              onComplete: () => TaskActions.complete(context, ref, row),
              onCompleteAndGenerate: () =>
                  TaskActions.completeAndGenerate(context, ref, row),
              onGenerateNext: () => TaskActions.generateNext(context, ref, row),
              onSnooze: () => TaskActions.snooze(context, ref, row),
              onEdit: () => context.push(RoutePath.taskEditOf(row.taskId)),
              onCancel: () => TaskActions.cancel(context, ref, row),
              onStopRepeat: row.repeatType.isRecurring
                  ? () => TaskActions.stopRepeat(context, ref, row.taskId)
                  : null,
              onDelete: () => TaskActions.deleteTask(context, ref, row.taskId),
            ),
          );
        }
        if (row is Widget) return row;
        return const SizedBox.shrink();
      },
    );
  }
}

/// 列表底部分页控件。
class _PendingListFooter extends StatelessWidget {
  const _PendingListFooter({
    required this.hasMore,
    required this.isLoadingMore,
    required this.onLoadMore,
  });

  final bool hasMore;
  final bool isLoadingMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    if (!hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Center(
        child: TextButton(
          onPressed: onLoadMore,
          child: Text(context.l10n.commonLoadMore),
        ),
      ),
    );
  }
}

/// 今日概览卡片。
class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.stats});

  final TaskStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = TaskStatusColors.of(context);
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${DateTimeUtils.formatDate(now, l10n: l10n)}  '
          '${DateTimeUtils.weekdayLabel(now.weekday, l10n: l10n)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _StatItem(
                    label: l10n.taskTodayPending,
                    value: stats.pendingToday,
                    color: colors.pending,
                  ),
                ),
                _divider(theme),
                Expanded(
                  child: _StatItem(
                    label: l10n.taskOverdue,
                    value: stats.overdue,
                    color: colors.overdue,
                  ),
                ),
                _divider(theme),
                Expanded(
                  child: _StatItem(
                    label: l10n.taskAllOpen,
                    value: stats.totalOpen,
                    color: colors.completed,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider(ThemeData theme) {
    return Container(
      width: 1,
      height: 28,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Text(
          '$value',
          style: theme.textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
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

/// 任务日程标题行：提供全部展开 / 全部折叠。
class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({
    required this.onExpandAll,
    required this.onCollapseAll,
  });

  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Text(l10n.taskSchedule, style: theme.textTheme.titleSmall),
          const Spacer(),
          TextButton(
            onPressed: onExpandAll,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: Text(l10n.commonExpandAll),
          ),
          TextButton(
            onPressed: onCollapseAll,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: Text(l10n.commonCollapseAll),
          ),
        ],
      ),
    );
  }
}

/// 日期分组头部：整行可点击展开/折叠。
class _DateGroupHeader extends StatelessWidget {
  const _DateGroupHeader({
    super.key,
    required this.group,
    required this.expanded,
    required this.onTap,
  });

  final TaskDateGroup group;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = TaskStatusColors.of(context);
    final accent = group.isOverdueGroup
        ? colors.overdue
        : group.isToday
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            Icon(
              expanded
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_right_rounded,
              size: 20,
              color: accent,
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                group.title(context.l10n),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (group.relativeLabel(context.l10n) != null) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  group.relativeLabel(context.l10n)!,
                  style: theme.textTheme.labelSmall?.copyWith(color: accent),
                ),
              ),
            ],
            if (group.overdueCount > 0) ...<Widget>[
              const SizedBox(width: 6),
              Text(
                context.l10n.taskOverdueCount(group.overdueCount),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.overdue,
                ),
              ),
            ],
            const Spacer(),
            Text(
              context.l10n.taskItemCount(group.totalCount),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 通知权限 / 精确闹钟提示横幅。
///
/// 权限正常时自动隐藏；精确闹钟被撤销时也会出现（提醒仍会送达，但可能延后）。
class _NotificationBanner extends ConsumerWidget {
  const _NotificationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(notificationStatusProvider);
    final value = status.value;
    if (value == null || !value.platformSupported) {
      return const SizedBox.shrink();
    }
    final needsPermission = !value.granted;
    final needsExactAlarm = value.granted && !value.exactAlarmAllowed;
    if (!needsPermission && !needsExactAlarm) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            needsPermission
                ? Icons.notifications_off_outlined
                : Icons.alarm_off_outlined,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              needsPermission
                  ? (value.exactAlarmAllowed
                        ? context.l10n.notificationDenied
                        : '${context.l10n.notificationDenied}, '
                              '${context.l10n.settingsExactAlarmDenied}')
                  : context.l10n.settingsExactAlarmDenied,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              final service = ref.read(notificationServiceProvider);
              if (needsPermission) {
                final granted = await service.requestPermission();
                ref.invalidate(notificationStatusProvider);
                if (!granted) {
                  if (context.mounted) {
                    showAppSnack(
                      context,
                      context.l10n.notificationDenied,
                      isError: true,
                    );
                  }
                  return;
                }
              }
              final result = await service.requestExactAlarmPermission();
              ref.invalidate(notificationStatusProvider);
              if (context.mounted) {
                showAppSnack(
                  context,
                  result.message,
                  isError: result.outcome == ExactAlarmRequestOutcome.failed,
                );
              }
            },
            child: Text(
              needsPermission
                  ? context.l10n.notificationDeniedAction
                  : context.l10n.notificationExactAction,
            ),
          ),
          TextButton(
            onPressed: () => context.push(RoutePath.notificationHealth),
            child: Text(context.l10n.commonCheck),
          ),
        ],
      ),
    );
  }
}
