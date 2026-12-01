import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_definition.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/data/models/task_query.dart';
import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskDefinition> seedDefinition({
    required String id,
    required String title,
    RepeatType repeatType = RepeatType.none,
    RepeatRule? rule,
  }) async {
    final now = DateTime.now();
    final definition = TaskDefinition(
      id: id,
      title: title,
      repeatType: repeatType,
      repeatRule: rule,
      initialReminderAt: now.toUtc(),
      timezone: env.timezoneService.name,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    await env.taskDao.insert(definition);
    return definition;
  }

  Future<void> seedInstance({
    required String id,
    required String taskId,
    required String title,
    required DateTime scheduledAt,
    TaskStatus status = TaskStatus.pending,
    DateTime? completedAt,
    String? description,
  }) async {
    final instance = TaskInstance(
      id: id,
      taskId: taskId,
      titleSnapshot: title,
      descriptionSnapshot: description,
      scheduledAt: scheduledAt.toUtc(),
      reminderAt: scheduledAt.toUtc(),
      status: status,
      snoozeCount: 0,
      completedAt: completedAt?.toUtc(),
      createdAt: scheduledAt.toUtc(),
      updatedAt: scheduledAt.toUtc(),
    );
    await env.instanceDao.insert(instance);
  }

  group('分页查询', () {
    test('按 20 条分页且在数据库层完成', () async {
      final definition = await seedDefinition(id: 'task-a', title: '分页任务');
      final base = DateTime(2026, 1, 1, 9, 0);

      for (var index = 0; index < 25; index++) {
        await seedInstance(
          id: 'instance-$index',
          taskId: definition.id,
          title: '任务 $index',
          scheduledAt: base.add(Duration(days: index)),
        );
      }

      final firstPage = await env.repository.page(
        const TaskQuery(limit: 20, offset: 0),
      );
      expect(firstPage.length, 20);

      final secondPage = await env.repository.page(
        const TaskQuery(limit: 20, offset: 20),
      );
      expect(secondPage.length, 5);

      expect(await env.repository.count(const TaskQuery()), 25);
    });

    test('默认按计划时间倒序', () async {
      final definition = await seedDefinition(id: 'task-b', title: '排序任务');
      await seedInstance(
        id: 'old',
        taskId: definition.id,
        title: '早',
        scheduledAt: DateTime(2026, 1, 1, 9, 0),
      );
      await seedInstance(
        id: 'new',
        taskId: definition.id,
        title: '晚',
        scheduledAt: DateTime(2026, 3, 1, 9, 0),
      );

      final items = await env.repository.page(const TaskQuery());
      expect(items.first.id, 'new');
      expect(items.last.id, 'old');
    });
  });

  group('筛选与搜索', () {
    test('按状态筛选', () async {
      final definition = await seedDefinition(id: 'task-c', title: '状态筛选');
      await seedInstance(
        id: 'done',
        taskId: definition.id,
        title: '已完成',
        scheduledAt: DateTime(2026, 2, 1, 9, 0),
        status: TaskStatus.completed,
        completedAt: DateTime(2026, 2, 1, 10, 0),
      );
      await seedInstance(
        id: 'pending',
        taskId: definition.id,
        title: '待处理',
        scheduledAt: DateTime(2026, 2, 2, 9, 0),
      );

      final completed = await env.repository.page(
        const TaskQuery(statuses: <TaskStatus>{TaskStatus.completed}),
      );
      expect(completed.length, 1);
      expect(completed.single.id, 'done');
    });

    test('按重复类型筛选（关联任务定义）', () async {
      final weekly = await seedDefinition(
        id: 'task-weekly',
        title: '每周任务',
        repeatType: RepeatType.weekly,
        rule: const RepeatRule.weekly(1),
      );
      final once = await seedDefinition(id: 'task-once', title: '一次性任务');

      await seedInstance(
        id: 'w-1',
        taskId: weekly.id,
        title: '每周',
        scheduledAt: DateTime(2026, 2, 3, 9, 0),
      );
      await seedInstance(
        id: 'o-1',
        taskId: once.id,
        title: '一次性',
        scheduledAt: DateTime(2026, 2, 4, 9, 0),
      );

      final weeklyOnly = await env.repository.page(
        const TaskQuery(repeatType: RepeatType.weekly),
      );
      expect(weeklyOnly.length, 1);
      expect(weeklyOnly.single.id, 'w-1');
    });

    test('关键词搜索标题与描述', () async {
      final definition = await seedDefinition(id: 'task-d', title: '搜索任务');
      await seedInstance(
        id: 's-1',
        taskId: definition.id,
        title: '数据库备份',
        description: '每日全量备份',
        scheduledAt: DateTime(2026, 2, 5, 9, 0),
      );
      await seedInstance(
        id: 's-2',
        taskId: definition.id,
        title: '证书检查',
        description: '检查 SSL 证书有效期',
        scheduledAt: DateTime(2026, 2, 6, 9, 0),
      );

      final byTitle = await env.repository.page(const TaskQuery(keyword: '备份'));
      expect(byTitle.single.id, 's-1');

      final byDescription = await env.repository.page(
        const TaskQuery(keyword: '证书'),
      );
      expect(byDescription.single.id, 's-2');
    });

    test('LIKE 通配符被转义，不会匹配全部数据', () async {
      final definition = await seedDefinition(id: 'task-e', title: '转义任务');
      await seedInstance(
        id: 'e-1',
        taskId: definition.id,
        title: '100% 磁盘占用',
        scheduledAt: DateTime(2026, 2, 7, 9, 0),
      );
      await seedInstance(
        id: 'e-2',
        taskId: definition.id,
        title: '普通任务',
        scheduledAt: DateTime(2026, 2, 8, 9, 0),
      );

      final result = await env.repository.page(
        const TaskQuery(keyword: '100%'),
      );
      expect(result.length, 1);
      expect(result.single.id, 'e-1');
    });

    test('按日期范围筛选', () async {
      final definition = await seedDefinition(id: 'task-f', title: '日期筛选');
      await seedInstance(
        id: 'f-1',
        taskId: definition.id,
        title: '范围内',
        scheduledAt: DateTime(2026, 3, 10, 9, 0),
      );
      await seedInstance(
        id: 'f-2',
        taskId: definition.id,
        title: '范围外',
        scheduledAt: DateTime(2026, 5, 10, 9, 0),
      );

      final result = await env.repository.page(
        TaskQuery(
          from: DateTime(2026, 3, 1),
          to: DateTime(2026, 3, 31, 23, 59),
        ),
      );
      expect(result.single.id, 'f-1');
    });
  });

  group('统计与日志', () {
    test('按状态统计数量', () async {
      final definition = await seedDefinition(id: 'task-g', title: '统计任务');
      await seedInstance(
        id: 'g-1',
        taskId: definition.id,
        title: '完成 1',
        scheduledAt: DateTime(2026, 4, 1, 9, 0),
        status: TaskStatus.completed,
        completedAt: DateTime(2026, 4, 1, 10, 0),
      );
      await seedInstance(
        id: 'g-2',
        taskId: definition.id,
        title: '完成 2',
        scheduledAt: DateTime(2026, 4, 2, 9, 0),
        status: TaskStatus.completed,
        completedAt: DateTime(2026, 4, 2, 10, 0),
      );
      await seedInstance(
        id: 'g-3',
        taskId: definition.id,
        title: '待处理',
        scheduledAt: DateTime(2026, 4, 3, 9, 0),
      );

      final counts = await env.repository.countByStatus();
      expect(counts['completed'], 2);
      expect(counts['pending'], 1);
    });

    test('操作日志按时间倒序返回', () async {
      final definition = await seedDefinition(id: 'task-h', title: '日志任务');
      await seedInstance(
        id: 'h-1',
        taskId: definition.id,
        title: '日志',
        scheduledAt: DateTime.now().add(const Duration(hours: 1)),
      );

      await env.service.completeInstance('h-1');

      final logs = await env.repository.actionLogs('h-1');
      expect(logs, isNotEmpty);
      expect(logs.first.actionType.name, 'completed');
    });
  });
}
