import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../tasks/data/models/task_query.dart';
import '../../../tasks/presentation/providers/task_list_providers.dart';
import '../../../tasks/presentation/widgets/task_actions.dart';
import '../../../tasks/presentation/widgets/task_card.dart';

/// Tab 1：待处理任务。
///
/// 按「已逾期 / 今日 / 明日 / 本周 / 后续」分组展示，
/// 顶部提供今日概览，支持下拉刷新。
class PendingTasksPage extends ConsumerWidget {
  const PendingTasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pendingTasksProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.pendingTitle),
        actions: <Widget>[
          IconButton(
            tooltip: AppStrings.settings,
            onPressed: () => context.push(RoutePath.settings),
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push(RoutePath.taskNew);
          await ref.read(pendingTasksProvider.notifier).refresh();
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text(AppStrings.addTask),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(pendingTasksProvider.notifier).refresh(),
        child: _buildBody(context, ref, state),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    PendingTasksState state,
  ) {
    if (state.isLoading && state.groups.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const <Widget>[
          SizedBox(height: 160),
          LoadingView(message: '正在加载任务…'),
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
            onRetry: () => ref.read(pendingTasksProvider.notifier).refresh(),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        96,
      ),
      children: <Widget>[
        _TodayHeader(stats: state.stats),
        const SizedBox(height: AppSpacing.md),
        const _NotificationBanner(),
        if (state.groups.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 56),
            child: EmptyState(
              icon: Icons.task_alt_rounded,
              title: AppStrings.pendingEmptyTitle,
              message: AppStrings.pendingEmptyMessage,
            ),
          )
        else
          for (final group in state.groups) ...<Widget>[
            _GroupHeader(
              label: group.group.label,
              count: group.tasks.length,
              isOverdue: group.group.name == 'overdue',
            ),
            for (final instance in group.tasks) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: TaskCard(
                  instance: instance,
                  onTap: () =>
                      context.push(RoutePath.taskDetailOf(instance.id)),
                  onComplete: () =>
                      TaskActions.complete(context, ref, instance),
                  onSnooze: () => TaskActions.snooze(context, ref, instance),
                  onEdit: () =>
                      context.push(RoutePath.taskEditOf(instance.taskId)),
                  onCancel: () => TaskActions.cancel(context, ref, instance),
                  onStopRepeat: instance.repeatType.isRecurring
                      ? () => TaskActions.stopRepeat(
                          context,
                          ref,
                          instance.taskId,
                        )
                      : null,
                  onDelete: () =>
                      TaskActions.deleteTask(context, ref, instance.taskId),
                ),
              ),
            ],
          ],
        _PendingListFooter(
          hasMore: state.hasMore,
          isLoadingMore: state.isLoadingMore,
          onLoadMore: () => ref.read(pendingTasksProvider.notifier).loadMore(),
        ),
      ],
    );
  }
}

/// 待处理列表底部分页控件。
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
        child: TextButton(onPressed: onLoadMore, child: const Text('加载更多')),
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
    final theme = Theme.of(context);
    final colors = TaskStatusColors.of(context);
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${DateTimeUtils.formatDate(now)}  ${DateTimeUtils.weekdayLabel(now.weekday)}',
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
                    label: AppStrings.todayPending,
                    value: stats.pendingToday,
                    color: colors.pending,
                  ),
                ),
                _divider(theme),
                Expanded(
                  child: _StatItem(
                    label: AppStrings.overdue,
                    value: stats.overdue,
                    color: colors.overdue,
                  ),
                ),
                _divider(theme),
                Expanded(
                  child: _StatItem(
                    label: AppStrings.todayCompleted,
                    value: stats.completedToday,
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

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.label,
    required this.count,
    required this.isOverdue,
  });

  final String label;
  final int count;
  final bool isOverdue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isOverdue
        ? TaskStatusColors.of(context).overdue
        : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.sm,
        bottom: AppSpacing.sm,
        left: 2,
      ),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(color: color),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// 通知权限提示横幅。
class _NotificationBanner extends ConsumerWidget {
  const _NotificationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(notificationStatusProvider);
    final value = status.value;
    if (value == null || !value.platformSupported || value.granted) {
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
            Icons.notifications_off_outlined,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              value.exactAlarmAllowed
                  ? AppStrings.notificationDenied
                  : '${AppStrings.notificationDenied}，${AppStrings.exactAlarmDenied}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              final service = ref.read(notificationServiceProvider);
              final granted = await service.requestPermission();
              if (!context.mounted) return;
              if (!granted) {
                await service.requestExactAlarmPermission();
              }
              ref.invalidate(notificationStatusProvider);
              if (!granted && context.mounted) {
                showAppSnack(
                  context,
                  AppStrings.notificationDenied,
                  isError: true,
                );
              }
            },
            child: const Text(AppStrings.notificationDeniedAction),
          ),
        ],
      ),
    );
  }
}
