import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/task_action_log.dart';
import '../../data/models/task_definition.dart';
import '../../data/models/task_instance.dart';
import '../widgets/task_actions.dart';
import '../widgets/task_status_chip.dart';

/// 任务详情页：展示基本信息、状态、时间与操作记录。
class TaskDetailPage extends ConsumerStatefulWidget {
  const TaskDetailPage({
    super.key,
    required this.instanceId,
    this.autoSnooze = false,
  });

  final String instanceId;

  /// 由通知"稍后提醒"按钮进入时自动弹出延迟选项。
  final bool autoSnooze;

  @override
  ConsumerState<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends ConsumerState<TaskDetailPage> {
  TaskInstance? _instance;
  TaskDefinition? _definition;
  List<TaskActionLog> _logs = const <TaskActionLog>[];
  bool _loading = true;
  String? _error;
  bool _autoSnoozeHandled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = ref.read(taskRepositoryProvider);
      final instance = await repository.findInstance(widget.instanceId);
      if (instance == null) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = '任务记录不存在或已被删除';
        });
        return;
      }
      final definition = await repository.findDefinition(instance.taskId);
      final logs = await repository.actionLogs(instance.id);
      if (!mounted) return;
      setState(() {
        _instance = instance;
        _definition = definition;
        _logs = logs;
        _loading = false;
      });
      _maybeAutoSnooze();
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppStrings.loadFailed;
      });
    }
  }

  void _maybeAutoSnooze() {
    if (!widget.autoSnooze || _autoSnoozeHandled) return;
    final instance = _instance;
    if (instance == null || !instance.isOpen) return;
    _autoSnoozeHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _snooze());
  }

  @override
  Widget build(BuildContext context) {
    final instance = _instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.taskDetailTitle),
        actions: <Widget>[
          if (instance != null) ...<Widget>[
            IconButton(
              tooltip: AppStrings.edit,
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            PopupMenuButton<String>(
              tooltip: AppStrings.more,
              onSelected: _handleMenu,
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                if (instance.repeatType.isRecurring)
                  const PopupMenuItem<String>(
                    value: 'stopRepeat',
                    child: Text(AppStrings.stopRepeat),
                  ),
                const PopupMenuItem<String>(
                  value: 'delete',
                  child: Text(AppStrings.delete),
                ),
              ],
            ),
          ],
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: instance == null || !instance.isOpen
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _snooze,
                        icon: const Icon(Icons.snooze_rounded, size: 18),
                        label: const Text(AppStrings.snoozeTitle),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _complete,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text(AppStrings.done),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载任务详情…');
    if (_error != null) return ErrorState(message: _error!, onRetry: _load);

    final instance = _instance!;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      TaskStatusChip(
                        status: instance.status,
                        isOverdue: instance.isOverdue(),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      if (instance.repeatType.isRecurring)
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.repeat_rounded,
                              size: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              _definition?.repeatLabel ??
                                  instance.repeatType.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    instance.titleSnapshot,
                    style: theme.textTheme.titleLarge,
                  ),
                  if ((instance.descriptionSnapshot ?? '')
                      .isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      instance.descriptionSnapshot!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _InfoCard(
            children: <Widget>[
              _InfoRow(
                label: AppStrings.planTimeLabel,
                value: DateTimeUtils.formatDateTime(instance.scheduledAt),
              ),
              _InfoRow(
                label: AppStrings.remindTimeLabel,
                value: DateTimeUtils.formatDateTime(instance.reminderAt),
              ),
              _InfoRow(
                label: AppStrings.statusLabel,
                value: instance.isOverdue()
                    ? '${instance.status.label}（已逾期）'
                    : instance.status.label,
              ),
              if (instance.snoozeCount > 0)
                _InfoRow(
                  label: AppStrings.snoozeCountLabel,
                  value: '${instance.snoozeCount} 次',
                ),
              _InfoRow(
                label: AppStrings.createdAtLabel,
                value: DateTimeUtils.formatDateTime(instance.createdAt),
              ),
              if (instance.completedAt != null)
                _InfoRow(
                  label: AppStrings.completedAtLabel,
                  value: DateTimeUtils.formatDateTime(instance.completedAt!),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(AppStrings.actionHistory, style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          if (_logs.isEmpty)
            Text(
              AppStrings.noActionHistory,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Column(
                  children: <Widget>[
                    for (
                      var index = 0;
                      index < _logs.length;
                      index++
                    ) ...<Widget>[
                      _LogTile(log: _logs[index]),
                      if (index != _logs.length - 1)
                        Divider(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.5,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _complete() async {
    final instance = _instance;
    if (instance == null) return;
    final ok = await TaskActions.complete(context, ref, instance);
    if (ok) await _load();
  }

  Future<void> _snooze() async {
    final instance = _instance;
    if (instance == null) return;
    final ok = await TaskActions.snooze(context, ref, instance);
    if (ok) await _load();
  }

  Future<void> _edit() async {
    final instance = _instance;
    if (instance == null) return;
    await context.push(RoutePath.taskEditOf(instance.taskId));
    await _load();
  }

  Future<void> _handleMenu(String value) async {
    final instance = _instance;
    if (instance == null) return;
    if (value == 'stopRepeat') {
      final ok = await TaskActions.stopRepeat(context, ref, instance.taskId);
      if (ok) await _load();
      return;
    }
    if (value == 'delete') {
      final ok = await TaskActions.deleteTask(context, ref, instance.taskId);
      if (ok && mounted) context.pop();
    }
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Column(children: children),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.log});

  final TaskActionLog log;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(_icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(log.actionType.label, style: theme.textTheme.bodyMedium),
                if (_detailText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _detailText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            DateTimeUtils.formatShortDateTime(log.createdAt),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  String get _detailText {
    final oldValue = log.oldValue;
    final newValue = log.newValue;
    if (oldValue != null && newValue != null) return '$oldValue → $newValue';
    return newValue ?? oldValue ?? '';
  }

  IconData get _icon {
    switch (log.actionType) {
      case TaskActionType.created:
        return Icons.add_circle_outline_rounded;
      case TaskActionType.updated:
        return Icons.edit_outlined;
      case TaskActionType.completed:
        return Icons.check_circle_outline_rounded;
      case TaskActionType.snoozed:
        return Icons.snooze_rounded;
      case TaskActionType.cancelled:
        return Icons.block_rounded;
      case TaskActionType.repeatStopped:
        return Icons.stop_circle_outlined;
      case TaskActionType.deleted:
        return Icons.delete_outline_rounded;
      case TaskActionType.notificationFailed:
        return Icons.notifications_off_outlined;
      case TaskActionType.notificationRestored:
        return Icons.notifications_active_outlined;
    }
  }
}
