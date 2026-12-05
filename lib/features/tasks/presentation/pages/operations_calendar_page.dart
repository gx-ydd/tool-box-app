import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/task_instance.dart';
import '../widgets/task_status_chip.dart';

/// 运维日历：月视图 + 指定日期任务查询。
class OperationsCalendarPage extends ConsumerStatefulWidget {
  const OperationsCalendarPage({super.key});

  @override
  ConsumerState<OperationsCalendarPage> createState() =>
      _OperationsCalendarPageState();
}

class _OperationsCalendarPageState
    extends ConsumerState<OperationsCalendarPage> {
  late DateTime _month;
  DateTime _selectedDay = DateTime.now();
  Map<String, List<TaskInstance>> _byDay = <String, List<TaskInstance>>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final from = DateTime(_month.year, _month.month, 1);
    final to = DateTime(_month.year, _month.month + 1, 1);
    final instances = await ref
        .read(taskRepositoryProvider)
        .between(from, to, limit: 500);
    final grouped = <String, List<TaskInstance>>{};
    for (final instance in instances) {
      final key = DateTimeUtils.dateKey(instance.reminderAt);
      grouped.putIfAbsent(key, () => <TaskInstance>[]).add(instance);
    }
    if (!mounted) return;
    setState(() {
      _byDay = grouped;
      _loading = false;
    });
  }

  Future<void> _pickDay(DateTime day) async {
    setState(() => _selectedDay = day);
    final items = _byDay[DateTimeUtils.dateKey(day)] ?? const <TaskInstance>[];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  '${DateTimeUtils.formatDate(day)} '
                  '${DateTimeUtils.weekdayLabel(day.weekday)} · ${items.length} 项任务',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const EmptyState(
                        icon: Icons.event_available_outlined,
                        title: '当天没有任务',
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final instance = items[index];
                          return ListTile(
                            leading: Icon(
                              instance.isOpen
                                  ? Icons.radio_button_unchecked
                                  : Icons.check_circle_outline,
                              size: 20,
                            ),
                            title: Text(instance.titleSnapshot),
                            subtitle: Text(
                              '${DateTimeUtils.formatTime(instance.reminderAt)}'
                              ' · ${instance.categoryNameSnapshot ?? '其他'}',
                            ),
                            trailing: TaskStatusChip(
                              status: instance.status,
                              isOverdue:
                                  instance.isOpen &&
                                  instance.reminderAt.isBefore(DateTime.now()),
                            ),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              context.push(RoutePath.taskDetailOf(instance.id));
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstDay = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTimeUtils.daysInMonth(_month.year, _month.month);
    // 周一为一周起始：weekday 1~7 -> 偏移 0~6。
    final leading = firstDay.weekday - 1;
    final today = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('运维日历'),
        actions: <Widget>[
          IconButton(
            tooltip: '回到今天',
            onPressed: () {
              setState(() {
                _month = DateTime(today.year, today.month);
                _selectedDay = today;
              });
              _load();
            },
            icon: const Icon(Icons.today_outlined),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '${_month.year} 年 ${_month.month} 月',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: <Widget>[
                    for (final label in const <String>[
                      '一',
                      '二',
                      '三',
                      '四',
                      '五',
                      '六',
                      '日',
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    childAspectRatio: 0.95,
                  ),
                  itemCount: leading + daysInMonth,
                  itemBuilder: (context, index) {
                    if (index < leading) return const SizedBox.shrink();
                    final day = index - leading + 1;
                    final date = DateTime(_month.year, _month.month, day);
                    final key = DateTimeUtils.dateKey(date);
                    final items = _byDay[key] ?? const <TaskInstance>[];
                    final openCount = items.where((item) => item.isOpen).length;
                    final isToday = DateTimeUtils.isSameDay(date, today);
                    final isSelected = DateTimeUtils.isSameDay(
                      date,
                      _selectedDay,
                    );
                    return InkWell(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      onTap: () => _pickDay(date),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? theme.colorScheme.primaryContainer
                              : isToday
                              ? theme.colorScheme.surfaceContainerHighest
                              : null,
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusSm,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text(
                              '$day',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: isToday
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            if (items.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: openCount > 0
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.outline,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$openCount/${items.length}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 9,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('选中日期的任务', style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                ...(_byDay[DateTimeUtils.dateKey(_selectedDay)] ??
                        const <TaskInstance>[])
                    .map(
                      (instance) => Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: ListTile(
                          title: Text(instance.titleSnapshot),
                          subtitle: Text(
                            '${DateTimeUtils.formatTime(instance.reminderAt)}'
                            ' · ${instance.categoryNameSnapshot ?? '其他'}',
                          ),
                          trailing: TaskStatusChip(
                            status: instance.status,
                            isOverdue:
                                instance.isOpen &&
                                instance.reminderAt.isBefore(DateTime.now()),
                          ),
                          onTap: () =>
                              context.push(RoutePath.taskDetailOf(instance.id)),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }
}
