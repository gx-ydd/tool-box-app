import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/notification_reconcile_service.dart';

import 'helpers/test_env.dart';

/// R10：通知对账不能把「未处理任务超过 1000 条」当成「任务不存在」。
///
/// 旧实现用 `findOpen(limit: 1000)` 的结果同时做三件事（调度窗口、存在性判断、
/// 逾期统计），导致排在第 1000 条之后的有效任务，其通知会被当成残留取消。
void main() {
  late TestEnv env;

  setUp(() async {
    AppL10n.debugLocale = const Locale('zh');
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  test('未处理任务超过 1000 条时，窗口外任务的已注册通知不会被误删', () async {
    final now = DateTime.now();
    final definition = await env.service.createTask(
      title: '基准任务',
      reminderAt: now.add(const Duration(minutes: 5)),
      repeatType: RepeatType.none,
    );

    // 构造 1200 条未处理记录：前 1150 条逾期（不再挂通知），
    // 末尾 50 条在未来，其中最后一条挂着一个已注册通知。
    const total = 1200;
    final tailId = 'tail-instance';
    final tailNotificationId = 999001;
    final tailReminder = now.add(const Duration(days: 3));

    await env.database.db.transaction((txn) async {
      for (var index = 0; index < total; index++) {
        final isTail = index == total - 1;
        final reminder = isTail
            ? tailReminder
            : now.subtract(Duration(minutes: total - index));
        final instance = TaskInstance(
          id: isTail ? tailId : 'bulk-$index',
          taskId: definition.id,
          titleSnapshot: '批量任务 $index',
          scheduledAt: reminder.toUtc(),
          reminderAt: reminder.toUtc(),
          status: TaskStatus.pending,
          snoozeCount: 0,
          createdAt: now,
          updatedAt: now,
          notificationId: isTail ? tailNotificationId : null,
          notificationStatus: isTail
              ? NotificationStatus.scheduled
              : NotificationStatus.pending,
          notificationScheduledAt: isTail ? tailReminder.toUtc() : null,
        );
        await env.instanceDao.insertIn(txn, instance);
      }
    });

    // 系统侧：仅登记最后一条记录的通知。
    env.notifications.scheduled[tailNotificationId] = tailReminder.toUtc();
    env.notifications.scheduledPayloads[tailNotificationId] = tailId;

    final result = await env.reconcileService.reconcile();

    expect(
      env.notifications.scheduled.containsKey(tailNotificationId),
      isTrue,
      reason: '有效任务的通知不得因为排在列表第 1000 条之后被取消',
    );
    expect(
      env.notifications.cancelled,
      isNot(contains(tailNotificationId)),
      reason: '对账不得把有效通知判为残留',
    );
    expect(result.overdue, total - 1, reason: '逾期统计应覆盖全部未处理记录');
    expect(result.cancelled, 0);

    final reloaded = await env.instanceDao.findById(tailId);
    expect(reloaded!.notificationStatus, NotificationStatus.scheduled);
  });

  test('已删除任务的残留通知仍会被取消', () async {
    final now = DateTime.now();
    final definition = await env.service.createTask(
      title: '待删除任务',
      reminderAt: now.add(const Duration(hours: 2)),
      repeatType: RepeatType.none,
    );
    final instance = (await env.instanceDao.findByTask(definition.id)).first;
    final notificationId = instance.notificationId!;
    final instanceId = instance.id;

    await env.service.deleteTask(definition.id);

    // 模拟「删除任务时通知没能取消」的残留：系统里仍挂着该记录的通知。
    env.notifications.scheduled[notificationId] = instance.reminderAt;
    env.notifications.scheduledPayloads[notificationId] = instanceId;

    final result = await env.reconcileService.reconcile();

    expect(result.cancelled, greaterThanOrEqualTo(1));
    expect(
      env.notifications.scheduled.containsKey(notificationId),
      isFalse,
      reason: '已删除任务的残留通知必须被清理',
    );
  });

  test('并发对账不会丢事件：进行中的请求会补跑一轮', () async {
    final now = DateTime.now();
    await env.service.createTask(
      title: '并发任务',
      reminderAt: now.add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
    );

    // 两个对账同时发起：第二个不得静默丢弃。
    final first = env.reconcileService.reconcile();
    final second = env.reconcileService.reconcile();
    final results = await Future.wait(<Future<dynamic>>[first, second]);

    expect(results.length, 2);
    // 两轮跑完后系统里只应存在一条通知（不重复注册）。
    expect(env.notifications.scheduled, hasLength(1));
    final pending = await env.instanceDao.findOpen();
    expect(pending.single.notificationStatus, NotificationStatus.scheduled);
  });

  test('并发请求拿到本轮真实结果，不用上一轮的 lastResult 冒充', () async {
    final now = DateTime.now();
    await env.service.createTask(
      title: '并发结果任务',
      reminderAt: now.add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
    );

    final first = env.reconcileService.reconcile();
    await Future<void>.delayed(Duration.zero);
    final second = env.reconcileService.reconcile();
    final results = await Future.wait(<Future<NotificationReconcileResult>>[
      first,
      second,
    ]);

    // F07：等待方必须拿到同一轮的真实结果，而不是缓存里的上一轮。
    expect(identical(results[0], results[1]), isTrue);
    expect(results[1].total, greaterThan(0));
  });
}
