import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/core/constants/storage_keys.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_action_log.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    // 降级原因与对账摘要按当前语言生成，这里固定简体中文断言文案。
    AppL10n.debugLocale = const Locale('zh');
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskInstance> createTaskInstance({DateTime? reminder}) async {
    final definition = await env.service.createTask(
      title: '巡检任务',
      reminderAt: reminder ?? DateTime.now().add(const Duration(hours: 2)),
      repeatType: RepeatType.none,
    );
    final instances = await env.instanceDao.findByTask(definition.id);
    return instances.first;
  }

  test('系统通知缺失时补注册，并写回 scheduled 状态', () async {
    final instance = await createTaskInstance();
    // 模拟系统侧通知丢失（例如被系统清理）。
    env.notifications.scheduled.clear();
    env.notifications.scheduledPayloads.clear();

    final result = await env.reconcileService.reconcile();

    expect(result.registered, 1);
    expect(env.notifications.scheduled, hasLength(1));

    final reloaded = await env.instanceDao.findById(instance.id);
    expect(reloaded!.notificationStatus, NotificationStatus.scheduled);
    expect(reloaded.notificationScheduledAt, isNotNull);
  });

  test('已完成任务的残留通知会被取消', () async {
    final instance = await createTaskInstance();
    await env.service.completeInstance(instance.id);

    // 模拟一条遗留通知。
    env.notifications.scheduled[8888] = DateTime.now().add(
      const Duration(hours: 1),
    );
    env.notifications.scheduledPayloads[8888] = instance.id;

    final result = await env.reconcileService.reconcile();

    expect(result.cancelled, greaterThanOrEqualTo(1));
    expect(env.notifications.scheduled.containsKey(8888), isFalse);
  });

  test('提醒时间变化后取消旧通知并按新时间重注册', () async {
    final instance = await createTaskInstance();
    final oldNotificationId = instance.notificationId!;
    final newReminder = instance.reminderAt.add(const Duration(hours: 1));

    await env.instanceDao.updateIn(
      env.database.db,
      instance.copyWith(reminderAt: newReminder),
    );

    final result = await env.reconcileService.reconcile();

    expect(env.notifications.cancelled, contains(oldNotificationId));
    expect(result.registered, 1);
    expect(env.notifications.scheduled[oldNotificationId], newReminder);
  });

  test('逾期任务标记 expired，只发一条汇总提醒且不重复', () async {
    final reminder = DateTime.now().add(const Duration(minutes: 30));
    final instance = await createTaskInstance(reminder: reminder);
    final later = reminder.add(const Duration(minutes: 5));

    final first = await env.reconcileService.reconcile(now: later);

    expect(first.expired, 1);
    expect(first.overdue, 1);
    expect(env.notifications.overdueSummaries, <String>['1']);
    expect(env.notifications.scheduled, isEmpty);

    final reloaded = await env.instanceDao.findById(instance.id);
    expect(reloaded!.notificationStatus, NotificationStatus.expired);
    expect(reloaded.notificationId, isNull);

    // 再次对账不应重复标记或重复补提醒。
    final second = await env.reconcileService.reconcile(now: later);
    expect(second.expired, 0);
    expect(env.notifications.overdueSummaries, hasLength(1));
  });

  test('超过滚动窗口的通知被取消并标记为等待调度', () async {
    final definition = await env.service.createTask(
      title: '基准任务',
      reminderAt: DateTime.now().add(const Duration(days: 1)),
      repeatType: RepeatType.none,
    );

    final base = DateTime.now().add(const Duration(days: 2));
    final now = DateTime.now();
    // 已有 1 条，再补 64 条，共 65 条未来提醒。
    for (var index = 0; index < 64; index++) {
      final reminder = base.add(Duration(minutes: index + 1));
      final id = 20000 + index;
      final instance = TaskInstance(
        id: 'extra-$index',
        taskId: definition.id,
        titleSnapshot: '任务 $index',
        scheduledAt: reminder.toUtc(),
        reminderAt: reminder.toUtc(),
        status: TaskStatus.pending,
        snoozeCount: 0,
        createdAt: now,
        updatedAt: now,
        notificationId: id,
        notificationStatus: NotificationStatus.scheduled,
        notificationScheduledAt: reminder.toUtc(),
      );
      await env.instanceDao.insert(instance);
      env.notifications.scheduled[id] = reminder.toUtc();
      env.notifications.scheduledPayloads[id] = instance.id;
    }

    final result = await env.reconcileService.reconcile();

    expect(result.waiting, 5);
    expect(result.cancelled, 5);
    expect(result.healthy, 60);
    expect(env.notifications.scheduled, hasLength(60));
    expect(
      await env.instanceDao.countByNotificationStatus(),
      containsPair(NotificationStatus.pending, 5),
    );
  });

  test('调度失败记录原因与重试次数，下次对账自动重试', () async {
    env.notifications.failNextSchedule = true;
    final instance = await createTaskInstance();

    final failed = await env.instanceDao.findById(instance.id);
    expect(failed!.notificationStatus, NotificationStatus.failed);
    expect(failed.notificationRetryCount, 1);
    expect(failed.notificationError, isNotNull);

    final logs = await env.logDao.findByInstance(instance.id);
    expect(
      logs.any((log) => log.actionType == TaskActionType.notificationFailed),
      isTrue,
    );

    final result = await env.reconcileService.reconcile();
    expect(result.registered, 1);

    final retried = await env.instanceDao.findById(instance.id);
    expect(retried!.notificationStatus, NotificationStatus.scheduled);
    expect(retried.notificationRetryCount, 0);
    expect(retried.notificationError, isNull);
  });

  test('缺少精确闹钟权限时降级为非精确并标记 deferred', () async {
    env.notifications.exactAllowed = false;
    final instance = await createTaskInstance();

    final reloaded = await env.instanceDao.findById(instance.id);
    expect(reloaded!.notificationStatus, NotificationStatus.deferred);
    expect(reloaded.notificationError, contains('精确闹钟'));

    final result = await env.reconcileService.reconcile();
    expect(result.healthy, 1);
    expect(result.registered, 0);
  });

  test('精确闹钟授权恢复后，deferred 通知升级为精确注册', () async {
    env.notifications.exactAllowed = false;
    final instance = await createTaskInstance();

    final deferred = await env.instanceDao.findById(instance.id);
    expect(deferred!.notificationStatus, NotificationStatus.deferred);

    // 模拟用户在系统设置中开启精确闹钟权限。
    env.notifications.exactAllowed = true;
    final result = await env.reconcileService.reconcile();

    expect(result.registered, 1);
    final upgraded = await env.instanceDao.findById(instance.id);
    expect(upgraded!.notificationStatus, NotificationStatus.scheduled);
    expect(upgraded.notificationError, isNull);
  });

  test('精确闹钟权限被撤销后，scheduled 通知降级重排', () async {
    final instance = await createTaskInstance();
    expect(
      (await env.instanceDao.findById(instance.id))!.notificationStatus,
      NotificationStatus.scheduled,
    );

    env.notifications.exactAllowed = false;
    final result = await env.reconcileService.reconcile();

    expect(result.deferred, 1);
    final downgraded = await env.instanceDao.findById(instance.id);
    expect(downgraded!.notificationStatus, NotificationStatus.deferred);
    expect(downgraded.notificationError, contains('精确闹钟'));
  });

  test('同一记录的重复通知只保留一个', () async {
    final instance = await createTaskInstance();
    final originalId = instance.notificationId!;
    env.notifications.scheduled[7777] = instance.reminderAt;
    env.notifications.scheduledPayloads[7777] = instance.id;

    final result = await env.reconcileService.reconcile();

    expect(result.cancelled, 1);
    expect(env.notifications.scheduled.containsKey(7777), isFalse);
    expect(env.notifications.scheduled.containsKey(originalId), isTrue);
  });

  test('对账结果与最近同步时间被持久化', () async {
    await createTaskInstance();
    final result = await env.reconcileService.reconcile();

    expect(
      env.storageService.getInt(StorageKeys.notificationLastReconcileAt),
      isNotNull,
    );
    expect(env.reconcileService.lastResult, isNotNull);
    expect(result.checkedAt, isA<DateTime>());
    expect(
      env.storageService.getString(
        StorageKeys.notificationLastReconcileSummary,
      ),
      contains('注册'),
    );
  });

  test('重复对账保持幂等，不重复注册', () async {
    await createTaskInstance();

    final first = await env.reconcileService.reconcile();
    expect(first.registered, 0);
    expect(first.healthy, 1);

    final second = await env.reconcileService.reconcile();
    expect(second.registered, 0);
    expect(second.cancelled, 0);
    expect(env.notifications.scheduled, hasLength(1));
  });
}
