import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/snooze_option.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/pending_grouper.dart';

TaskInstance buildInstance({
  required String id,
  required DateTime reminderAt,
  TaskStatus status = TaskStatus.pending,
  RepeatType repeatType = RepeatType.none,
}) {
  return TaskInstance(
    id: id,
    taskId: 'task-$id',
    titleSnapshot: '任务 $id',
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
  group('PendingGrouper', () {
    test('按逾期/今日/明日/本周/后续分组', () {
      final now = DateTime(2026, 12, 1, 10, 0); // 周二
      final instances = <TaskInstance>[
        buildInstance(id: '1', reminderAt: DateTime(2026, 12, 1, 8, 0)),
        buildInstance(id: '2', reminderAt: DateTime(2026, 12, 1, 15, 0)),
        buildInstance(id: '3', reminderAt: DateTime(2026, 12, 2, 9, 0)),
        buildInstance(id: '4', reminderAt: DateTime(2026, 12, 4, 9, 0)),
        buildInstance(id: '5', reminderAt: DateTime(2026, 12, 25, 9, 0)),
      ];

      final groups = PendingGrouper.group(instances, now: now);

      expect(groups.map((group) => group.group).toList(), <PendingGroup>[
        PendingGroup.overdue,
        PendingGroup.today,
        PendingGroup.tomorrow,
        PendingGroup.thisWeek,
        PendingGroup.later,
      ]);
      expect(groups[0].tasks.single.id, '1');
      expect(groups[1].tasks.single.id, '2');
      expect(groups[2].tasks.single.id, '3');
      expect(groups[3].tasks.single.id, '4');
      expect(groups[4].tasks.single.id, '5');
    });

    test('空分组不会出现在结果中', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = PendingGrouper.group(<TaskInstance>[
        buildInstance(id: '1', reminderAt: DateTime(2026, 12, 1, 15, 0)),
      ], now: now);
      expect(groups.length, 1);
      expect(groups.single.group, PendingGroup.today);
    });

    test('组内按提醒时间升序', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final groups = PendingGrouper.group(<TaskInstance>[
        buildInstance(id: 'a', reminderAt: DateTime(2026, 12, 1, 18, 0)),
        buildInstance(id: 'b', reminderAt: DateTime(2026, 12, 1, 12, 0)),
        buildInstance(id: 'c', reminderAt: DateTime(2026, 12, 1, 15, 0)),
      ], now: now);
      expect(groups.single.tasks.map((task) => task.id).toList(), <String>[
        'b',
        'c',
        'a',
      ]);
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
      ).copyWith(snoozeCount: 2);

      final restored = TaskInstance.fromMap(instance.toMap());
      expect(restored.id, instance.id);
      expect(restored.status, TaskStatus.snoozed);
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
