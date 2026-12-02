import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/snooze_option.dart';
import 'package:zodiac/features/tasks/data/models/task_action_log.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/data/models/task_query.dart';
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
      expect(instances.first.notificationStatus, NotificationStatus.scheduled);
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

    test('删除后全部任务列表、搜索与统计都不再包含该记录', () async {
      final now = DateTime.now();
      final removed = await env!.service.createTask(
        title: '要删除的任务',
        reminderAt: now.add(const Duration(days: 1)),
        repeatType: RepeatType.none,
      );
      final kept = await env!.service.createTask(
        title: '保留的任务',
        reminderAt: now.add(const Duration(days: 2)),
        repeatType: RepeatType.none,
      );

      await env!.service.deleteTask(removed.id);

      // 全部任务列表：已删除任务不再出现，其他任务不受影响。
      final page = await env!.repository.page(const TaskQuery());
      expect(page.map((item) => item.taskId), isNot(contains(removed.id)));
      expect(page.map((item) => item.taskId), contains(kept.id));
      expect(await env!.repository.count(const TaskQuery()), page.length);

      // 搜索同样过滤。
      final searched = await env!.repository.search('要删除');
      expect(searched, isEmpty);
      expect(await env!.repository.search('保留'), isNotEmpty);

      // 统计不再计入。
      final stats = await env!.repository.stats();
      expect(stats.totalOpen, 1);

      // 软删除只影响展示与业务入口：执行记录仍在库中，不物理删除。
      final rows = await env!.database.db.query(
        'task_instances',
        where: 'task_id = ?',
        whereArgs: <Object?>[removed.id],
      );
      expect(rows, isNotEmpty);
      // 业务查询统一把「已删除任务」视为不存在，避免残留操作。
      expect(
        await env!.instanceDao.findById(rows.first['id'] as String),
        isNull,
      );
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

  group('编辑任务', () {
    /// 把任务的执行记录改成"已逾期"（计划时间与提醒时间都在过去）。
    ///
    /// 表上有 (task_id, scheduled_at) 唯一索引，必须逐条改，否则会冲突。
    Future<void> makeOverdue(String taskId, DateTime at) async {
      final instances = await env!.instanceDao.findByTask(taskId);
      for (final instance in instances) {
        await env!.database.db.update(
          'task_instances',
          <String, Object?>{
            'scheduled_at': DateTimeUtils.toUtcMs(at.toUtc()),
            'reminder_at': DateTimeUtils.toUtcMs(at.toUtc()),
          },
          where: 'id = ?',
          whereArgs: <Object?>[instance.id],
        );
        at = at.add(const Duration(milliseconds: 1));
      }
    }

    test('逾期记录修改提醒时间后立即生效（不再停留在旧时间）', () async {
      final now = DateTime.now();
      final definition = await env!.service.createTask(
        title: '证书续费',
        reminderAt: now.add(const Duration(hours: 1)),
        repeatType: RepeatType.none,
      );
      await makeOverdue(definition.id, now.subtract(const Duration(hours: 5)));

      final target = DateTime(
        now.year,
        now.month,
        now.day,
        9,
      ).add(const Duration(days: 2));

      await env!.service.updateTask(
        taskId: definition.id,
        title: '证书续费（已改期）',
        reminderAt: target,
        repeatType: RepeatType.none,
      );

      final open = await env!.repository.openInstances(limit: 10);
      expect(open, hasLength(1));
      expect(open.first.titleSnapshot, '证书续费（已改期）');
      expect(open.first.scheduledAt, target.toUtc());
      expect(open.first.reminderAt, target.toUtc());
      expect(open.first.status, TaskStatus.pending);
      expect(open.first.notificationStatus, NotificationStatus.scheduled);
      // 旧时间的闹钟已取消，新时间已注册。
      expect(
        env!.notifications.scheduled[open.first.notificationId],
        target.toUtc(),
      );
    });

    test('逾期 + 未来记录同时存在时，按新时间重排且不重复', () async {
      final now = DateTime.now();
      final anchor = now.add(const Duration(hours: 1));
      final definition = await env!.service.createTask(
        title: '每周巡检',
        reminderAt: anchor,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(anchor.weekday),
      );
      await makeOverdue(definition.id, now.subtract(const Duration(hours: 3)));
      // 生成第二天（未来）的记录。
      await env!.service.rollForward(taskId: definition.id);
      expect(
        (await env!.repository.openInstances(limit: 20)).length,
        greaterThanOrEqualTo(2),
      );

      final target = DateTime(
        now.year,
        now.month,
        now.day,
        8,
      ).add(const Duration(days: 2));

      await env!.service.updateTask(
        taskId: definition.id,
        title: '每周巡检',
        reminderAt: target,
        repeatType: RepeatType.weekly,
        repeatRule: RepeatRule.weekly(target.weekday),
      );

      final open = await env!.repository.openInstances(limit: 30);
      final times = open.map((item) => item.scheduledAt).toList();
      expect(times.toSet().length, times.length, reason: '不应出现重复时间');
      expect(times.first, target.toUtc());
      expect(times.every((time) => !time.isBefore(target.toUtc())), isTrue);
      // 周期任务会从新时间继续补齐后续记录。
      expect(open.length, greaterThan(1));
    });

    test('延迟过的记录修改时间后回到待处理，并保留延迟日志', () async {
      final now = DateTime.now();
      final definition = await env!.service.createTask(
        title: '备份数据库',
        reminderAt: now.add(const Duration(hours: 1)),
        repeatType: RepeatType.none,
      );
      final instance = (await env!.instanceDao.findByTask(definition.id)).first;
      await env!.service.snoozeInstance(instance.id, SnoozeOption.tenMinutes);

      final target = DateTime(
        now.year,
        now.month,
        now.day,
        10,
      ).add(const Duration(days: 1));

      await env!.service.updateTask(
        taskId: definition.id,
        title: '备份数据库',
        reminderAt: target,
        repeatType: RepeatType.none,
      );

      final open = await env!.repository.openInstances(limit: 10);
      expect(open, hasLength(1));
      expect(open.first.id, instance.id, reason: '保留原记录以保留日志');
      expect(open.first.scheduledAt, target.toUtc());
      expect(open.first.status, TaskStatus.pending);
      expect(open.first.snoozeCount, 1);

      final logs = await env!.logDao.findByInstance(instance.id);
      expect(
        logs.any((log) => log.actionType == TaskActionType.snoozed),
        isTrue,
      );
    });

    test('只改标题时提醒时间保持不变', () async {
      final now = DateTime.now();
      final reminder = now.add(const Duration(hours: 3));
      final definition = await env!.service.createTask(
        title: '旧标题',
        reminderAt: reminder,
        repeatType: RepeatType.none,
      );

      await env!.service.updateTask(
        taskId: definition.id,
        title: '新标题',
        description: '补充说明',
        reminderAt: definition.initialReminderAt,
        repeatType: RepeatType.none,
      );

      final open = await env!.repository.openInstances(limit: 10);
      expect(open, hasLength(1));
      expect(open.first.titleSnapshot, '新标题');
      expect(open.first.descriptionSnapshot, '补充说明');
      expect(
        DateTimeUtils.toUtcMs(open.first.scheduledAt),
        DateTimeUtils.toUtcMs(definition.initialReminderAt),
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
      expect(instance.notificationStatus, NotificationStatus.failed);

      final logs = await env!.logDao.findByInstance(instance.id);
      expect(
        logs.any((log) => log.actionType == TaskActionType.notificationFailed),
        isTrue,
      );
    });
  });
}
