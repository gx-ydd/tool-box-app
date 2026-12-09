import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/constants/storage_keys.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';

import 'helpers/test_env.dart';

/// V3.4.2 / F06：通知语言首次同步。
///
/// 旧版本没有 `notification.locale_tag` 标记，升级后系统里已注册的旧语言通知
/// 必须被识别为「需要重排」，而不是永远停留在旧语言。
void main() {
  late TestEnv env;

  setUp(() async {
    AppL10n.debugLocale = const Locale('zh');
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskInstance> createInstance({String title = '巡检任务'}) async {
    final definition = await env.service.createTask(
      title: title,
      reminderAt: DateTime.now().add(const Duration(hours: 2)),
      repeatType: RepeatType.none,
    );
    final instances = await env.instanceDao.findByTask(definition.id);
    return instances.first;
  }

  String? storedTag() =>
      env.storageService.getString(StorageKeys.notificationLocaleTag);

  test('旧版本升级且没有语言标记：已注册通知会按当前语言重排一次', () async {
    final instance = await createInstance();
    await env.storageService.remove(StorageKeys.notificationLocaleTag);
    expect(storedTag(), isNull);

    final result = await env.reconcileService.reconcile();

    expect(result.registered, 1, reason: '首次没有标记时必须重排已注册通知');
    expect(result.healthy, 0);
    expect(storedTag(), 'zh');
    // 通知 ID 与提醒时间保持不变，只是重新注册。
    expect(env.notifications.scheduled.keys, <int>[instance.notificationId!]);
    expect(
      env.notifications.scheduled[instance.notificationId!],
      instance.reminderAt,
    );
  });

  test('已注册中文通知切换到英文后会被重排，标记同步更新', () async {
    final instance = await createInstance();
    expect(storedTag(), 'zh');

    AppL10n.debugLocale = const Locale('en');
    final result = await env.reconcileService.reconcile();

    expect(result.registered, 1);
    expect(storedTag(), 'en');
    expect(env.notifications.scheduled, hasLength(1));
    expect(
      env.notifications.scheduled.containsKey(instance.notificationId),
      isTrue,
    );
  });

  test('同步过程中语言再次变化：安排补跑，且不把本轮标记为已完成', () async {
    await createInstance();
    expect(storedTag(), 'zh');

    AppL10n.debugLocale = const Locale('en');
    // 第一条通知注册后立刻切回中文，模拟用户在对账过程中又改了语言。
    env.notifications.onSchedule = (_) {
      AppL10n.debugLocale = const Locale('zh');
    };

    final result = await env.reconcileService.reconcile();

    expect(result.rerun, isTrue, reason: '语言在轮次中变化必须补跑');
    // 补跑轮使用稳定语言重新判断，最终标记与最后一次稳定语言一致。
    expect(storedTag(), 'zh');
    expect(env.notifications.scheduled, hasLength(1));
    env.notifications.onSchedule = null;
  });

  test('语言同步失败时不写标记，下一轮继续修复', () async {
    final instance = await createInstance();
    await env.storageService.remove(StorageKeys.notificationLocaleTag);

    env.notifications.failNextSchedule = true;
    final failed = await env.reconcileService.reconcile();

    expect(failed.failed, 1);
    expect(storedTag(), isNull, reason: '同步未完成不得标记为已同步');

    final retried = await env.reconcileService.reconcile();

    expect(retried.registered, 1);
    expect(storedTag(), 'zh');
    expect(env.notifications.scheduled[instance.notificationId], isNotNull);
  });

  test('相同语言重复对账不产生不必要重注册', () async {
    await createInstance();

    final first = await env.reconcileService.reconcile();
    final second = await env.reconcileService.reconcile();

    expect(first.healthy, 1);
    expect(first.registered, 0);
    expect(second.healthy, 1);
    expect(second.registered, 0);
    expect(second.cancelled, 0);
  });

  test('语言重排不改变任务状态、不重复生成周期任务', () async {
    final instance = await createInstance();
    final tasksBefore = await env.taskDao.findAll();
    final instancesBefore = await env.instanceDao.findByTask(instance.taskId);
    await env.storageService.remove(StorageKeys.notificationLocaleTag);

    await env.reconcileService.reconcile();

    final tasksAfter = await env.taskDao.findAll();
    final instancesAfter = await env.instanceDao.findByTask(instance.taskId);
    expect(tasksAfter, hasLength(tasksBefore.length));
    expect(instancesAfter, hasLength(instancesBefore.length));
    final reloaded = await env.instanceDao.findById(instance.id);
    expect(reloaded!.status, TaskStatus.pending);
    expect(reloaded.reminderAt, instance.reminderAt);
    expect(reloaded.scheduledAt, instance.scheduledAt);
  });
}
