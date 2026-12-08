import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/theme/app_theme.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/presentation/widgets/task_card.dart';
import 'package:zodiac/features/tasks/presentation/widgets/task_status_chip.dart';
import 'helpers/l10n_test_env.dart';

TaskInstance buildInstance({
  TaskStatus status = TaskStatus.pending,
  DateTime? reminderAt,
  RepeatType repeatType = RepeatType.none,
}) {
  final reminder = reminderAt ?? DateTime.now().add(const Duration(hours: 2));
  return TaskInstance(
    id: 'instance-1',
    taskId: 'task-1',
    titleSnapshot: '检查服务器磁盘使用率',
    descriptionSnapshot: '登录跳板机执行 df -h',
    scheduledAt: reminder,
    reminderAt: reminder,
    status: status,
    snoozeCount: 0,
    createdAt: reminder,
    updatedAt: reminder,
    repeatType: repeatType,
  );
}

Widget wrap(Widget child) {
  return MaterialApp(
    locale: chineseTestLocale,
    localizationsDelegates: testLocalizationsDelegates,
    supportedLocales: testSupportedLocales,
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('状态标签使用文字与图标共同标识状态', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Column(
          children: <Widget>[
            TaskStatusChip(status: TaskStatus.pending),
            TaskStatusChip(status: TaskStatus.snoozed),
            TaskStatusChip(status: TaskStatus.completed),
            TaskStatusChip(status: TaskStatus.cancelled),
          ],
        ),
      ),
    );

    expect(find.text('待处理'), findsOneWidget);
    expect(find.text('已延迟'), findsOneWidget);
    expect(find.text('已完成'), findsOneWidget);
    expect(find.text('已取消'), findsOneWidget);
    expect(find.byIcon(Icons.snooze_rounded), findsOneWidget);
  });

  testWidgets('逾期任务标签显示为「已逾期」', (tester) async {
    await tester.pumpWidget(
      wrap(TaskStatusChip(status: TaskStatus.pending, isOverdue: true)),
    );

    expect(find.text('已逾期'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('任务卡片展示标题、描述、重复标记与快捷操作', (tester) async {
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 360,
          child: TaskCard(
            instance: buildInstance(repeatType: RepeatType.weekly),
            onTap: () {},
            onComplete: () {},
            onSnooze: () {},
            onDelete: () {},
          ),
        ),
      ),
    );

    expect(find.text('检查服务器磁盘使用率'), findsOneWidget);
    expect(find.text('登录跳板机执行 df -h'), findsOneWidget);
    expect(find.text('每周'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.snooze_rounded), findsOneWidget);
    expect(find.byTooltip('更多'), findsOneWidget);
  });

  testWidgets('已完成任务隐藏快捷操作', (tester) async {
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 360,
          child: TaskCard(
            instance: buildInstance(status: TaskStatus.completed),
            onTap: () {},
            onComplete: () {},
            onSnooze: () {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.check_circle_outline_rounded), findsNothing);
    expect(find.text('已完成'), findsOneWidget);
  });

  test('浅色与深色主题都注入了任务状态语义色', () {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.extension<TaskStatusColors>(), isNotNull);
    expect(dark.extension<TaskStatusColors>(), isNotNull);
    expect(
      light.extension<TaskStatusColors>()!.overdue,
      isNot(dark.extension<TaskStatusColors>()!.overdue),
    );
  });
}
