import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'package:zodiac/features/home/presentation/pages/pending_tasks_page.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/data/models/task_query.dart';
import 'package:zodiac/features/tasks/domain/services/task_grouping_service.dart';
import 'package:zodiac/features/tasks/presentation/providers/task_list_providers.dart';
import 'helpers/l10n_test_env.dart';

/// 固定返回预置数据的通知器，避免组件测试依赖数据库。
class _FakePendingNotifier extends PendingTasksNotifier {
  _FakePendingNotifier(this._state);

  final PendingTasksState _state;

  @override
  PendingTasksState build() => _state;

  @override
  Future<void> refresh({
    bool silent = false,
    bool syncReminders = false,
  }) async {}
}

TaskInstance buildInstance({
  required String id,
  required String title,
  required DateTime reminderAt,
}) {
  return TaskInstance(
    id: id,
    taskId: 'task-$id',
    titleSnapshot: title,
    scheduledAt: reminderAt,
    reminderAt: reminderAt,
    status: TaskStatus.pending,
    snoozeCount: 0,
    createdAt: reminderAt,
    updatedAt: reminderAt,
    repeatType: RepeatType.weekly,
  );
}

TaskDateGroup buildGroup({
  required DateTime day,
  required List<TaskInstance> tasks,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  return TaskDateGroup(
    day: day,
    tasks: tasks,
    now: current,
    totalCount: tasks.length,
  );
}

Widget wrap(Widget child, PendingTasksState state) {
  return ProviderScope(
    overrides: [
      pendingTasksProvider.overrideWith(() => _FakePendingNotifier(state)),
    ],
    child: MaterialApp(
      locale: chineseTestLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      theme: AppTheme.light(),
      home: child,
    ),
  );
}

void main() {
  testWidgets('待处理页展示概览与自然日分组', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final overdueAt = now.subtract(const Duration(hours: 2));
    final yesterday = DateTime(now.year, now.month, now.day - 1);

    final state = PendingTasksState(
      isLoading: false,
      groups: <TaskDateGroup>[
        buildGroup(
          day: yesterday,
          now: now,
          tasks: <TaskInstance>[
            buildInstance(id: '1', title: '逾期巡检', reminderAt: overdueAt),
          ],
        ),
        buildGroup(
          day: today,
          now: now,
          tasks: <TaskInstance>[
            buildInstance(
              id: '2',
              title: '今日备份',
              reminderAt: now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      ],
      stats: const TaskStats(
        pendingToday: 1,
        overdue: 1,
        completedToday: 3,
        totalOpen: 2,
      ),
    );

    await tester.pumpWidget(wrap(const PendingTasksPage(), state));
    await tester.pump();

    expect(find.text('今日待处理'), findsOneWidget);
    expect(find.text('已逾期'), findsWidgets);
    expect(find.text('全部待处理'), findsOneWidget);
    expect(find.text('逾期巡检'), findsOneWidget);
    expect(find.text('今日备份'), findsOneWidget);
    // 分组标题包含相对日期标签。
    expect(find.text('昨天'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
  });

  testWidgets('点击日期分组头部可折叠任务列表', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final state = PendingTasksState(
      isLoading: false,
      groups: <TaskDateGroup>[
        buildGroup(
          day: today,
          now: now,
          tasks: <TaskInstance>[
            buildInstance(
              id: '2',
              title: '今日备份',
              reminderAt: now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      ],
      stats: const TaskStats(pendingToday: 1, totalOpen: 1),
    );

    await tester.pumpWidget(wrap(const PendingTasksPage(), state));
    await tester.pump();
    expect(find.text('今日备份'), findsOneWidget);

    await tester.tap(find.text('今天'));
    await tester.pump();
    expect(find.text('今日备份'), findsNothing);

    // 再次点击恢复展开。
    await tester.tap(find.text('今天'));
    await tester.pump();
    expect(find.text('今日备份'), findsOneWidget);
  });

  testWidgets('全部折叠与全部展开按钮可用', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final state = PendingTasksState(
      isLoading: false,
      groups: <TaskDateGroup>[
        buildGroup(
          day: today,
          now: now,
          tasks: <TaskInstance>[
            buildInstance(
              id: '2',
              title: '今日备份',
              reminderAt: now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      ],
      stats: const TaskStats(pendingToday: 1, totalOpen: 1),
    );

    await tester.pumpWidget(wrap(const PendingTasksPage(), state));
    await tester.pump();

    await tester.tap(find.text('全部折叠'));
    await tester.pump();
    expect(find.text('今日备份'), findsNothing);

    await tester.tap(find.text('全部展开'));
    await tester.pump();
    expect(find.text('今日备份'), findsOneWidget);
  });

  testWidgets('空数据时展示空态提示', (tester) async {
    await tester.pumpWidget(
      wrap(const PendingTasksPage(), const PendingTasksState(isLoading: false)),
    );
    await tester.pump();

    expect(find.text('暂无待处理任务'), findsOneWidget);
    expect(find.text('新建任务'), findsOneWidget);
  });

  testWidgets('存在更多记录时展示加载更多入口', (tester) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final state = PendingTasksState(
      isLoading: false,
      hasMore: true,
      groups: <TaskDateGroup>[
        buildGroup(
          day: today,
          now: now,
          tasks: <TaskInstance>[
            buildInstance(
              id: '9',
              title: '分页任务',
              reminderAt: now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      ],
      stats: const TaskStats(pendingToday: 1, totalOpen: 1),
    );

    await tester.pumpWidget(wrap(const PendingTasksPage(), state));
    await tester.pump();

    expect(find.text('加载更多'), findsOneWidget);
  });

  testWidgets('加载失败时展示错误状态与重试入口', (tester) async {
    await tester.pumpWidget(
      wrap(
        const PendingTasksPage(),
        const PendingTasksState(isLoading: false, errorMessage: '加载任务失败，请稍后重试'),
      ),
    );
    await tester.pump();

    expect(find.text('加载任务失败，请稍后重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
}
