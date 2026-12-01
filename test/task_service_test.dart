import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/snooze_option.dart';
import 'package:zodiac/features/tasks/data/models/task_action_log.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'helpers/test_env.dart';

void main() {
  TestEnv? env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env?.dispose();
    env = null;
  });

  group('创建任务', () {
    test('生成任务定义、执行记录、操作日志与通知', () async {
      final reminder = DateTime.now().add(const Duration(hours: 2));
      final definition = await env!.service.createTask(
        title: '  检查服务器磁盘  ',
        description: '  清理 /var/log  ',
        reminderAt: reminder,
        repeatType: RepeatType.none,
      );

      expect(definition.title, '检查服务器磁盘');
      expect(definition.description, '清理 /var/log');
      expect(definition.isActive, isTrue);

      final instances = await env!.instanceDao.findByTask(definition.id);
      expect(instances.length, 1);
      expect(instances.first.status, TaskStatus.pending);
      expect(instances.first.notificationState, NotificationState.scheduled);
      expect(env!.notifications.scheduled.length, 1);

      final logs = await env!.logDao.findByInstance(instances.first.id);
      expect(
        logs.any((log) => log.actionType == TaskActionType.created),
        isTrue,
      );
    });

    test('标题为空时拒绝创建', () async {
      expect(
        env!.service.createTask(
          title: '   ',
          reminderAt: DateTime.now().add(const Duration(hours: 1)),
          repeatType: RepeatType.none,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.validation,
          ),
        ),
      );
    });

    test('提醒时间早于当前时间时拒绝创建', () async {
      expect(
        env!.service.createTask(
          title: '过期任务',
          reminderAt: DateTime.now().subtract(const Duration(minutes: 1)),
          repeatType: RepeatType.none,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('周期任务缺少重复规则时拒绝创建', () async {
      expect(
        env!.service.createTask(
          title: '周期任务',
          reminderAt: DateTime.now().add(const Duration(days: 1)),
          repeatType: RepeatType.weekly,
        ),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('完成与延迟', () {
    test('标记完成后生成后续周期记录且重复操作幂等', () async {
      final reminder = DateTime.now().add(const Duration(days: 1));
      final definition = await env!.service.createTask(
        title: '每周巡检',
        reminderAt: reminder,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(reminder.weekday),
      );

      final first = (await env!.instanceDao.findByTask(definition.id)).first;
      expect(env!.notifications.scheduled, isNotEmpty);

      await env!.service.completeInstance(first.id);

      final completed = await env!.instanceDao.findById(first.id);
      expect(completed!.status, TaskStatus.completed);
      expect(completed.completedAt, isNotNull);
      // 完成后应取消该记录的通知。
      expect(env!.notifications.cancelled, contains(first.notificationId));

      final all = await env!.instanceDao.findByTask(definition.id);
      expect(all.length, greaterThan(1));

      final logCount = (await env!.logDao.findByInstance(first.id)).length;
      await env!.service.completeInstance(first.id);
      expect((await env!.logDao.findByInstance(first.id)).length, logCount);
      expect(
        (await env!.instanceDao.findById(first.id))!.status,
        TaskStatus.completed,
      );
    });

    test('延迟只改变提醒时间，不影响计划时间与周期规则', () async {
      final reminder = DateTime.now().add(const Duration(days: 1));
      final definition = await env!.service.createTask(
        title: '证书检查',
        reminderAt: reminder,
        repeatType: RepeatType.monthly,
        repeatRule: RepeatRule.monthly(reminder.day),
      );

      final first = (await env!.instanceDao.findByTask(definition.id)).first;
      final instanceCountBefore = (await env!.instanceDao.findByTask(
        definition.id,
      )).length;
      final scheduledBefore = env!.notifications.scheduled.length;

      await env!.service.snoozeInstance(first.id, SnoozeOption.oneMonth);

      // 延迟会取消旧通知并重新注册通知。
      expect(env!.notifications.cancelled, contains(first.notificationId));
      expect(env!.notifications.scheduled.length, scheduledBefore);

      final snoozed = await env!.instanceDao.findById(first.id);
      expect(snoozed!.status, TaskStatus.snoozed);
      expect(snoozed.snoozeCount, 1);
      expect(snoozed.scheduledAt, first.scheduledAt);

      final expected = DateTimeUtils.addMonths(DateTime.now(), 1);
      expect(
        snoozed.reminderAt.difference(expected.toUtc()).inMinutes.abs(),
        lessThanOrEqualTo(2),
      );

      // 延迟不会额外生成执行记录。
      expect(
        (await env!.instanceDao.findByTask(definition.id)).length,
        instanceCountBefore,
      );

      final definitionAfter = await env!.taskDao.findById(definition.id);
      expect(definitionAfter!.repeatType, RepeatType.monthly);
      expect(definitionAfter.repeatRule!.dayOfMonth, reminder.day);
    });

    test('已完成任务不能延迟', () async {
      final definition = await env!.service.createTask(
        title: '一次性任务',
        reminderAt: DateTime.now().add(const Duration(hours: 3)),
        repeatType: RepeatType.none,
      );
      final instance = (await env!.instanceDao.findByTask(definition.id)).first;
      await env!.service.completeInstance(instance.id);

      expect(
        env!.service.snoozeInstance(instance.id, SnoozeOption.oneHour),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('周期记录滚动生成', () {
    test('重复调用不会产生重复记录', () async {
      final reminder = DateTime.now().add(const Duration(days: 2));
      final definition = await env!.service.createTask(
        title: '周度备份',
        reminderAt: reminder,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(reminder.weekday),
      );

      final firstCount = (await env!.instanceDao.findByTask(
        definition.id,
      )).length;
      expect(firstCount, greaterThan(1));

      await env!.service.rollForward(taskId: definition.id);
      final secondCount = (await env!.instanceDao.findByTask(
        definition.id,
      )).length;

      expect(secondCount, firstCount);
    });

    test('相同任务与计划时间只允许一条记录', () async {
      final reminder = DateTime.now().add(const Duration(days: 3));
      final definition = await env!.service.createTask(
        title: '去重校验',
        reminderAt: reminder,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(reminder.weekday),
      );

      final existing = (await env!.instanceDao.findByTask(definition.id)).first;
      final duplicated = TaskInstance(
        id: 'duplicated-id',
        taskId: existing.taskId,
        titleSnapshot: existing.titleSnapshot,
        scheduledAt: existing.scheduledAt,
        reminderAt: existing.reminderAt,
        status: TaskStatus.pending,
        snoozeCount: 0,
        createdAt: existing.createdAt,
        updatedAt: existing.updatedAt,
      );

      final inserted = await env!.instanceDao.insertIfAbsent(duplicated);
      expect(inserted, isFalse);
      expect(
        (await env!.instanceDao.findByTask(
          definition.id,
        )).where((item) => item.scheduledAt == existing.scheduledAt).length,
        1,
      );
    });
  });

  group('删除与停止重复', () {
    test('删除任务后保留定义（软删除）并取消未处理记录与通知', () async {
      final reminder = DateTime.now().add(const Duration(hours: 5));
      final definition = await env!.service.createTask(
        title: '待删除任务',
        reminderAt: reminder,
        repeatType: RepeatType.none,
      );

      await env!.service.deleteTask(definition.id);

      final deleted = await env!.taskDao.findById(
        definition.id,
        includeDeleted: true,
      );
      expect(deleted, isNotNull);
      expect(deleted!.deletedAt, isNotNull);
      expect(deleted.isActive, isFalse);

      final instances = await env!.instanceDao.findByTask(definition.id);
      expect(instances, isNotEmpty);
      expect(
        instances.every((item) => item.status == TaskStatus.cancelled),
        isTrue,
      );
      expect(env!.notifications.scheduled, isEmpty);
    });

    test('停止重复后不再生成后续记录，仅保留最近一条待处理', () async {
      final reminder = DateTime.now().add(const Duration(days: 1));
      final definition = await env!.service.createTask(
        title: '停止重复',
        reminderAt: reminder,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(reminder.weekday),
      );

      await env!.service.stopRepeat(definition.id);

      final definitionAfter = await env!.taskDao.findById(definition.id);
      expect(definitionAfter!.isActive, isFalse);

      final instances = await env!.instanceDao.findByTask(definition.id);
      final openInstances = instances
          .where((item) => item.isOpen)
          .toList(growable: false);
      expect(openInstances.length, 1);

      final countBefore = instances.length;
      await env!.service.rollForward(taskId: definition.id);
      expect(
        (await env!.instanceDao.findByTask(definition.id)).length,
        countBefore,
      );
    });
  });

  group('通知调度失败处理', () {
    test('调度失败时记录失败状态与日志，不阻断任务创建', () async {
      env!.notifications.failNextSchedule = true;
      final reminder = DateTime.now().add(const Duration(hours: 4));

      final definition = await env!.service.createTask(
        title: '调度失败任务',
        reminderAt: reminder,
        repeatType: RepeatType.none,
      );

      final instance = (await env!.instanceDao.findByTask(definition.id)).first;
      expect(instance.notificationState, NotificationState.failed);

      final logs = await env!.logDao.findByInstance(instance.id);
      expect(
        logs.any((log) => log.actionType == TaskActionType.notificationFailed),
        isTrue,
      );
    });
  });
}
