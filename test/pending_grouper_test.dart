import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/snooze_option.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/task_grouping_service.dart';
import 'package:flutter/widgets.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/l10n/generated/app_localizations.dart';

TaskInstance buildInstance({
  required String id,
  required DateTime reminderAt,
  TaskStatus status = TaskStatus.pending,
  RepeatType repeatType = RepeatType.none,
  String? categoryName,
}) {
  return TaskInstance(
    id: id,
    taskId: 'task-$id',
    titleSnapshot: '任务 $id',
    categoryNameSnapshot: categoryName,
    scheduledAt: reminderAt,
    reminderAt: reminderAt,
    status: status,
    snoozeCount: 0,
    createdAt: reminderAt,
    updatedAt: reminderAt,
    repeatType: repeatType,
  );
}

void main() {
  // 断言针对中文文案：显式固定生效语言（默认回退英文）。
  setUp(() => AppL10n.debugLocale = const Locale('zh'));
  final AppLocalizations zh = lookupAppLocalizations(const Locale('zh'));
  const grouping = TaskGroupingService();

  group('TaskGroupingService', () {
    test('相同自然日的任务合并到同一分组', () {
      final now = DateTime(2026, 12, 1, 10, 0); // 周二
      final groups = grouping.group(<TaskInstance>[
        buildInstance(id: 'a', reminderAt: DateTime(2026, 12, 1, 18, 0)),
        buildInstance(id: 'b', reminderAt: DateTime(2026, 12, 1, 12, 0)),
        buildInstance(id: 'c', reminderAt: DateTime(2026, 12, 3, 9, 0)),
      ], now: now);

      expect(groups.length, 2);
      expect(groups.first.key, '2026-12-01');
      expect(groups.first.tasks.map((task) => task.id), <String>['b', 'a']);
      expect(groups.first.isToday, isTrue);
      expect(groups.first.relativeLabel(zh), '今天');
    });

    test('逾期分组优先，未来分组按日期升序', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = grouping.group(<TaskInstance>[
        buildInstance(id: 'future2', reminderAt: DateTime(2026, 12, 8, 9, 0)),
        buildInstance(id: 'today', reminderAt: DateTime(2026, 12, 1, 15, 0)),
        buildInstance(id: 'overdue', reminderAt: DateTime(2026, 11, 30, 9, 0)),
        buildInstance(id: 'future1', reminderAt: DateTime(2026, 12, 2, 9, 0)),
      ], now: now);

      expect(
        groups.map((group) => DateTimeUtils.dateKey(group.day)).toList(),
        <String>['2026-11-30', '2026-12-01', '2026-12-02', '2026-12-08'],
      );
      expect(groups.first.isOverdueGroup, isTrue);
      expect(groups.first.relativeLabel(zh), '昨天');
      expect(groups[1].relativeLabel(zh), '今天');
      expect(groups[2].relativeLabel(zh), '明天');
      expect(groups[3].relativeLabel(zh), isNull);
    });

    test('同一时间的任务按创建时间与 ID 稳定排序', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final same = DateTime(2026, 12, 1, 15, 0);
      final early = TaskInstance(
        id: 'z',
        taskId: 'task-z',
        titleSnapshot: '早创建',
        scheduledAt: same,
        reminderAt: same,
        status: TaskStatus.pending,
        snoozeCount: 0,
        createdAt: same.subtract(const Duration(minutes: 5)),
        updatedAt: same,
      );
      final late = TaskInstance(
        id: 'a',
        taskId: 'task-a',
        titleSnapshot: '晚创建',
        scheduledAt: same,
        reminderAt: same,
        status: TaskStatus.pending,
        snoozeCount: 0,
        createdAt: same,
        updatedAt: same,
      );

      final groups = grouping.group(<TaskInstance>[late, early], now: now);
      expect(groups.single.tasks.map((task) => task.id), <String>['z', 'a']);
    });

    test('跨年日期分组标题带年份', () {
      final now = DateTime(2026, 12, 31, 10, 0);
      final groups = grouping.group(<TaskInstance>[
        buildInstance(id: 'next-year', reminderAt: DateTime(2027, 1, 1, 9, 0)),
      ], now: now);

      expect(groups.single.title(zh), '2027年1月1日 周五');
      expect(groups.single.relativeLabel(zh), '明天');
    });

    test('延迟后的提醒时间会重新分组', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final instance = buildInstance(
        id: 'snoozed',
        reminderAt: DateTime(2026, 12, 1, 15, 0),
      );
      final snoozed = instance.copyWith(
        reminderAt: DateTime(2026, 12, 3, 9, 0),
        status: TaskStatus.snoozed,
        snoozeCount: 1,
      );

      final groups = grouping.group(<TaskInstance>[snoozed], now: now);
      expect(groups.single.key, '2026-12-03');
    });

    test('分组数量使用统计数据而非已加载数量', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = grouping.group(
        <TaskInstance>[
          buildInstance(id: 'a', reminderAt: DateTime(2026, 12, 2, 9, 0)),
        ],
        now: now,
        counts: <String, int>{'2026-12-02': 8},
      );

      expect(groups.single.tasks.length, 1);
      expect(groups.single.totalCount, 8);
      // 超过 3 条的未来分组默认折叠。
      expect(groups.single.defaultExpanded, isFalse);
    });

    test('默认展开规则：逾期与今日展开，未来不超过 3 条展开', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = grouping.group(<TaskInstance>[
        buildInstance(id: 'a', reminderAt: DateTime(2026, 11, 30, 9, 0)),
        buildInstance(id: 'b', reminderAt: DateTime(2026, 12, 1, 9, 0)),
        for (var i = 0; i < 3; i++)
          buildInstance(id: 'c$i', reminderAt: DateTime(2026, 12, 5, 9 + i, 0)),
        for (var i = 0; i < 4; i++)
          buildInstance(id: 'd$i', reminderAt: DateTime(2026, 12, 6, 9 + i, 0)),
      ], now: now);

      expect(groups.first.defaultExpanded, isTrue);
      expect(groups[1].defaultExpanded, isTrue);
      final small = groups.firstWhere((group) => group.key == '2026-12-05');
      final large = groups.firstWhere((group) => group.key == '2026-12-06');
      expect(small.defaultExpanded, isTrue);
      expect(large.defaultExpanded, isFalse);
    });

    test('分页数据合并时按 ID 去重', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final first = buildInstance(
        id: 'a',
        reminderAt: DateTime(2026, 12, 2, 9),
      );
      final second = buildInstance(
        id: 'b',
        reminderAt: DateTime(2026, 12, 2, 10),
      );
      final merged = grouping.mergePage(
        <TaskInstance>[first],
        <TaskInstance>[first, second],
      );
      expect(merged.map((item) => item.id), <String>['a', 'b']);

      final groups = grouping.group(merged, now: now);
      expect(groups.single.tasks.length, 2);
    });

    test('逾期任务数量按当前时间计算', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = grouping.group(<TaskInstance>[
        buildInstance(id: 'a', reminderAt: DateTime(2026, 12, 1, 9, 0)),
        buildInstance(id: 'b', reminderAt: DateTime(2026, 12, 1, 15, 0)),
      ], now: now);

      expect(groups.single.isToday, isTrue);
      expect(groups.single.overdueCount, 1);
    });
  });

  group('SnoozeOption', () {
    test('10 分钟 / 1 小时 / 1 星期按固定时长计算', () {
      final base = DateTime(2026, 12, 1, 10, 0);
      expect(
        SnoozeOption.tenMinutes.resolve(base),
        DateTime(2026, 12, 1, 10, 10),
      );
      expect(SnoozeOption.oneHour.resolve(base), DateTime(2026, 12, 1, 11, 0));
      expect(SnoozeOption.oneWeek.resolve(base), DateTime(2026, 12, 8, 10, 0));
    });

    test('1 个月按自然月计算（1 月 31 日 -> 2 月 28 日）', () {
      final base = DateTime(2026, 1, 31, 9, 0);
      expect(SnoozeOption.oneMonth.resolve(base), DateTime(2026, 2, 28, 9, 0));
    });

    test('3 个月按自然月计算（11 月 30 日 -> 次年 2 月 28 日）', () {
      final base = DateTime(2026, 11, 30, 9, 0);
      expect(
        SnoozeOption.threeMonths.resolve(base),
        DateTime(2027, 2, 28, 9, 0),
      );
    });

    test('闰年 1 月 31 日 + 1 个月为 2 月 29 日', () {
      final base = DateTime(2024, 1, 31, 9, 0);
      expect(SnoozeOption.oneMonth.resolve(base), DateTime(2024, 2, 29, 9, 0));
    });
  });

  group('TaskInstance 状态', () {
    test('待处理且提醒时间已过视为逾期', () {
      final instance = buildInstance(
        id: '1',
        reminderAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(instance.isOverdue(), isTrue);
      expect(instance.status.isOpen, isTrue);
    });

    test('已完成任务不会逾期', () {
      final instance = buildInstance(
        id: '2',
        reminderAt: DateTime.now().subtract(const Duration(days: 1)),
        status: TaskStatus.completed,
      );
      expect(instance.isOverdue(), isFalse);
    });

    test('copyWith 可以清空完成时间', () {
      final instance = buildInstance(
        id: '3',
        reminderAt: DateTime.now(),
        status: TaskStatus.completed,
      ).copyWith(completedAt: () => DateTime.now());

      expect(instance.completedAt, isNotNull);
      expect(instance.copyWith(completedAt: () => null).completedAt, isNull);
    });

    test('状态文案与开关语义', () {
      expect(TaskStatus.pending.label, '待处理');
      expect(TaskStatus.snoozed.label, '已延迟');
      expect(TaskStatus.completed.label, '已完成');
      expect(TaskStatus.cancelled.label, '已取消');
      expect(TaskStatus.cancelled.isOpen, isFalse);
      expect(TaskStatus.snoozed.isOpen, isTrue);
    });

    test('数据库映射往返', () {
      final instance = buildInstance(
        id: '4',
        reminderAt: DateTime.utc(2026, 12, 1, 8, 30),
        status: TaskStatus.snoozed,
        repeatType: RepeatType.weekly,
        categoryName: '数据库巡检',
      ).copyWith(snoozeCount: 2);

      final restored = TaskInstance.fromMap(instance.toMap());
      expect(restored.id, instance.id);
      expect(restored.status, TaskStatus.snoozed);
      expect(restored.categoryNameSnapshot, '数据库巡检');
      // repeatType 不是 task_instances 的字段，由查询关联任务定义补充。
      expect(restored.repeatType, RepeatType.none);
      expect(restored.snoozeCount, 2);
      expect(
        restored.reminderAt,
        DateTimeUtils.fromUtcMs(DateTimeUtils.toUtcMs(instance.reminderAt)),
      );
    });
  });
}
