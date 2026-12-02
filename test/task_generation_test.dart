import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskInstance> openInstanceOf(String taskId) async {
    final instances = await env.repository.historyOfTask(taskId);
    return instances.firstWhere((item) => item.isOpen);
  }

  test('预览按分类策略计算下一次提醒时间', () async {
    final source = await env.service.createTask(
      title: 'SSL 证书更换',
      description: '更换生产证书',
      reminderAt: DateTime.now().add(const Duration(minutes: 10)),
      repeatType: RepeatType.none,
      categoryId: 'ssl_certificate',
    );
    final instance = await openInstanceOf(source.id);
    // 模拟已完成。
    final completedAt = DateTime(2026, 12, 1, 15, 30);
    await env.instanceDao.update(
      instance.copyWith(
        status: TaskStatus.completed,
        completedAt: () => completedAt,
      ),
    );

    final preview = await env.generationService.preview(instance.id);
    expect(preview.reminderAt, DateTime(2027, 3, 1, 9, 0));
    expect(preview.strategyLabel, '3 个月后 · 09:00');
    expect(preview.existing, isEmpty);
  });

  test('生成下次待办继承字段并重新生成标识', () async {
    final source = await env.service.createTask(
      title: '数据库巡检',
      description: '检查主从状态',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
      categoryId: 'database_inspection',
      expiresAt: DateTime.now().add(const Duration(days: 30)),
      advanceReminderDays: 3,
    );
    final instance = await openInstanceOf(source.id);

    final reminder = DateTime.now().add(const Duration(days: 7));
    final result = await env.generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: reminder,
    );

    expect(result.definition.title, '数据库巡检');
    expect(result.definition.description, '检查主从状态');
    expect(result.definition.categoryId, 'database_inspection');
    expect(result.definition.repeatType, RepeatType.none);
    expect(result.definition.id, isNot(source.id));
    expect(result.definition.sourceTaskId, source.id);
    expect(result.definition.sourceTaskInstanceId, instance.id);
    expect(result.definition.taskChainId, source.id);
    expect(result.definition.generationIndex, 1);
    // 原任务的到期时间与提前天数不被继承。
    expect(result.definition.expiresAt, isNull);
    expect(result.definition.advanceReminderDays, isNull);
    expect(result.instance.id, isNot(instance.id));
    expect(result.instance.status, TaskStatus.pending);
    expect(result.instance.categoryNameSnapshot, '数据库巡检');
    expect(result.sourceCompleted, isFalse);

    // 原任务状态、提醒时间、历史记录不受影响。
    final reloadedSource = await env.repository.findInstance(instance.id);
    expect(reloadedSource!.status, TaskStatus.pending);
    expect(reloadedSource.reminderAt, instance.reminderAt);
    expect(
      env.notifications.scheduled.keys.contains(result.instance.notificationId),
      isFalse,
    );
  });

  test('完成并生成下次待办同时完成原任务', () async {
    final source = await env.service.createTask(
      title: '服务器巡检',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
      categoryId: 'server_inspection',
    );
    final instance = await openInstanceOf(source.id);
    final notificationId = instance.notificationId;
    expect(notificationId, isNotNull);

    final result = await env.generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: DateTime.now().add(const Duration(days: 7)),
      completeSource: true,
    );

    final completed = await env.repository.findInstance(instance.id);
    expect(completed!.status, TaskStatus.completed);
    expect(completed.completedAt, isNotNull);
    expect(env.notifications.scheduled.containsKey(notificationId), isFalse);

    final created = await env.repository.findInstance(result.instance.id);
    expect(created!.status, TaskStatus.pending);
    expect(created.notificationId, isNotNull);
    expect(
      env.notifications.scheduled.containsKey(created.notificationId),
      isTrue,
    );

    // 操作日志同时记录「完成」与「完成并生成」。
    final logs = await env.logDao.findByInstance(instance.id);
    expect(logs.any((log) => log.actionType.label == '标记完成'), isTrue);
    expect(logs.any((log) => log.actionType.label == '完成并生成下次待办'), isTrue);
  });

  test('重复生成被拒绝，用户确认后允许', () async {
    final source = await env.service.createTask(
      title: '域名续费',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
      categoryId: 'domain_renewal',
    );
    final instance = await openInstanceOf(source.id);
    final reminder = DateTime.now().add(const Duration(days: 30));

    await env.generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: reminder,
    );

    expect(
      () => env.generationService.generate(
        sourceInstanceId: instance.id,
        reminderAt: reminder,
      ),
      throwsA(
        isA<AppException>().having(
          (error) => error.message,
          'message',
          contains('已生成下次待办'),
        ),
      ),
    );

    final forced = await env.generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: reminder,
      allowDuplicate: true,
    );
    expect(forced.instance.status, TaskStatus.pending);
    expect((await env.repository.countByStatus())['pending'], 3);
  });

  test('原任务为周期任务时提示已存在自动重复规则', () async {
    final source = await env.service.createTask(
      title: '每周巡检',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.weekly,
      repeatRule: RepeatRule.weekly(DateTime.now().weekday),
    );
    final instance = await openInstanceOf(source.id);

    expect(
      () => env.generationService.generate(
        sourceInstanceId: instance.id,
        reminderAt: DateTime.now().add(const Duration(days: 7)),
      ),
      throwsA(
        isA<AppException>().having(
          (error) => error.message,
          'message',
          contains('周期重复规则'),
        ),
      ),
    );
  });

  test('已取消任务无法生成下次待办', () async {
    final source = await env.service.createTask(
      title: '取消的任务',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
    );
    final instance = await openInstanceOf(source.id);
    await env.service.cancelInstance(instance.id);

    expect(
      () => env.generationService.generate(
        sourceInstanceId: instance.id,
        reminderAt: DateTime.now().add(const Duration(days: 3)),
      ),
      throwsA(isA<AppException>()),
    );
  });

  test('提醒时间必须晚于当前时间', () async {
    final source = await env.service.createTask(
      title: '时间校验',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
    );
    final instance = await openInstanceOf(source.id);

    expect(
      () => env.generationService.generate(
        sourceInstanceId: instance.id,
        reminderAt: DateTime.now().subtract(const Duration(minutes: 5)),
      ),
      throwsA(
        isA<AppException>().having(
          (error) => error.message,
          'message',
          contains('晚于当前时间'),
        ),
      ),
    );
  });

  test('已生成的任务出现在任务链中，删除来源不级联删除后续任务', () async {
    final source = await env.service.createTask(
      title: '链式任务',
      reminderAt: DateTime.now().add(const Duration(hours: 1)),
      repeatType: RepeatType.none,
      categoryId: 'server_renewal',
    );
    final instance = await openInstanceOf(source.id);
    final first = await env.generationService.generate(
      sourceInstanceId: instance.id,
      reminderAt: DateTime.now().add(const Duration(days: 10)),
    );
    final firstInstance = await openInstanceOf(first.definition.id);
    final second = await env.generationService.generate(
      sourceInstanceId: firstInstance.id,
      reminderAt: DateTime.now().add(const Duration(days: 20)),
    );

    final definition = await env.taskDao.findById(second.definition.id);
    final chain = await env.generationService.chainOf(definition!);
    expect(chain.length, 3);
    expect(chain.map((item) => item.generationIndex), <int>[0, 1, 2]);

    await env.service.deleteTask(source.id);
    final stillThere = await env.repository.findInstance(second.instance.id);
    expect(stillThere!.status, TaskStatus.pending);
    final deletedSource = await env.taskDao.findById(
      source.id,
      includeDeleted: true,
    );
    expect(deletedSource!.isDeleted, isTrue);
  });
}
