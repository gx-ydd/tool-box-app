import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/ai_assistant/domain/ai_tool_registry.dart';
import 'package:zodiac/features/ai_assistant/domain/local_task_query_service.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_definition.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/recurrence_service.dart';
import 'helpers/test_env.dart';

void main() {
  late TestEnv env;
  late LocalTaskQueryService queryService;
  late AiToolRegistry registry;

  setUp(() async {
    env = await createTestEnv();
    queryService = LocalTaskQueryService(
      repository: env.repository,
      recurrenceService: const RecurrenceService(),
      timezoneService: env.timezoneService,
    );
    registry = AiToolRegistry(queryService: queryService);
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskDefinition> seedTask({
    required String id,
    required String title,
    RepeatType repeatType = RepeatType.none,
    RepeatRule? rule,
    String? description,
  }) async {
    final now = DateTime.now();
    final definition = TaskDefinition(
      id: id,
      title: title,
      description: description,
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
    required DateTime reminderAt,
    TaskStatus status = TaskStatus.pending,
    String? description,
  }) async {
    final instance = TaskInstance(
      id: id,
      taskId: taskId,
      titleSnapshot: title,
      descriptionSnapshot: description,
      scheduledAt: reminderAt.toUtc(),
      reminderAt: reminderAt.toUtc(),
      status: status,
      snoozeCount: 0,
      completedAt: status == TaskStatus.completed ? reminderAt.toUtc() : null,
      createdAt: reminderAt.toUtc(),
      updatedAt: reminderAt.toUtc(),
    );
    await env.instanceDao.insert(instance);
  }

  group('本地任务查询服务', () {
    test('今日任务包含待处理与已完成', () async {
      final now = DateTime.now();
      final todayNoon = DateTime(now.year, now.month, now.day, 12, 0);
      final definition = await seedTask(id: 'task-1', title: '今日巡检');

      await seedInstance(
        id: 'i-1',
        taskId: definition.id,
        title: '巡检 A',
        reminderAt: todayNoon,
      );
      await seedInstance(
        id: 'i-2',
        taskId: definition.id,
        title: '巡检 B',
        reminderAt: todayNoon.add(const Duration(hours: 2)),
        status: TaskStatus.completed,
      );
      await seedInstance(
        id: 'i-3',
        taskId: definition.id,
        title: '明天的任务',
        reminderAt: todayNoon.add(const Duration(days: 1)),
      );

      final tasks = await queryService.todayTasks();
      final ids = tasks.map((item) => item['instance_id']).toList();
      expect(ids, containsAll(<String>['i-1', 'i-2']));
      expect(ids, isNot(contains('i-3')));
      expect(tasks.length, 2);
    });

    test('按日期查询非法格式抛出校验异常', () async {
      expect(
        queryService.tasksByDate('2026/12/01'),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.validation,
          ),
        ),
      );
    });

    test('区间查询包含首尾两天', () async {
      final definition = await seedTask(id: 'task-2', title: '区间任务');
      await seedInstance(
        id: 'r-1',
        taskId: definition.id,
        title: '第一天',
        reminderAt: DateTime(2026, 3, 1, 9, 0),
      );
      await seedInstance(
        id: 'r-2',
        taskId: definition.id,
        title: '最后一天',
        reminderAt: DateTime(2026, 3, 5, 23, 0),
      );
      await seedInstance(
        id: 'r-3',
        taskId: definition.id,
        title: '范围外',
        reminderAt: DateTime(2026, 3, 6, 9, 0),
      );

      final tasks = await queryService.tasksInRange('2026-03-01', '2026-03-05');
      final ids = tasks.map((item) => item['instance_id']).toList();
      expect(ids, <String>['r-1', 'r-2']);
    });

    test('逾期任务只返回未处理且已过期', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'task-3', title: '逾期任务');
      await seedInstance(
        id: 'o-1',
        taskId: definition.id,
        title: '逾期',
        reminderAt: now.subtract(const Duration(hours: 2)),
      );
      await seedInstance(
        id: 'o-2',
        taskId: definition.id,
        title: '未来',
        reminderAt: now.add(const Duration(hours: 2)),
      );

      final overdue = await queryService.overdueTasks();
      expect(overdue.map((item) => item['instance_id']), <String>['o-1']);
    });

    test('关键词搜索命中标题与描述', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'task-4', title: '搜索');
      await seedInstance(
        id: 'k-1',
        taskId: definition.id,
        title: '数据库备份',
        description: '全量备份',
        reminderAt: now.add(const Duration(days: 1)),
      );
      await seedInstance(
        id: 'k-2',
        taskId: definition.id,
        title: '证书检查',
        reminderAt: now.add(const Duration(days: 2)),
      );

      final byTitle = await queryService.searchTasks('备份');
      expect(byTitle.single['instance_id'], 'k-1');

      final byDescription = await queryService.searchTasks('全量');
      expect(byDescription.single['instance_id'], 'k-1');

      expect(await queryService.searchTasks('  '), isEmpty);
    });

    test('统计包含完成率与今日概览', () async {
      final now = DateTime.now();
      final todayNoon = DateTime(now.year, now.month, now.day, 12);
      final definition = await seedTask(id: 'task-5', title: '统计');
      await seedInstance(
        id: 'st-1',
        taskId: definition.id,
        title: '完成',
        reminderAt: todayNoon.subtract(const Duration(days: 1)),
        status: TaskStatus.completed,
      );
      await seedInstance(
        id: 'st-2',
        taskId: definition.id,
        title: '待处理',
        reminderAt: todayNoon,
      );
      await seedInstance(
        id: 'st-3',
        taskId: definition.id,
        title: '再完成',
        reminderAt: todayNoon.subtract(const Duration(days: 2)),
        status: TaskStatus.completed,
      );

      final stats = await queryService.statistics();
      expect(stats['completed'], 2);
      expect(stats['pending'], 1);
      expect(stats['completion_rate'], closeTo(0.67, 0.01));
      expect(stats['today'], isA<Map<String, dynamic>>());
    });

    test('周期任务计划推算标记为 planned_only', () async {
      final now = DateTime.now();
      final nextWeek = now.add(const Duration(days: 7));
      final definition = await seedTask(
        id: 'task-6',
        title: '每周巡检',
        repeatType: RepeatType.weekly,
        rule: RepeatRule.weekly(nextWeek.weekday),
      );
      // 手工指定首次提醒时间，确保落在查询区间内。
      final seeded = definition.copyWith(initialReminderAt: nextWeek.toUtc());
      await env.taskDao.update(seeded);

      final start = DateTimeUtils.formatDate(now.add(const Duration(days: 1)));
      final end = DateTimeUtils.formatDate(now.add(const Duration(days: 30)));
      final result = await queryService.plannedOccurrences(
        start: start,
        end: end,
      );

      final planned = result['planned_tasks'] as List<dynamic>;
      expect(planned, isNotEmpty);
      expect(planned.first['planned_only'], isTrue);
      expect(planned.first['title'], '每周巡检');
    });

    test('本地上下文摘要包含当前时间与空任务提示', () async {
      final summary = await queryService.buildContextSummary();
      expect(summary, contains('当前时间'));
      expect(summary, contains('今日任务'));
      expect(summary, contains('未列出的任务即不存在'));
    });
  });

  group('AI 工具注册表', () {
    test('工具声明包含必填参数定义', () {
      final schemas = registry.schemas;
      expect(schemas.length, 9);

      final byDate = schemas.firstWhere(
        (item) =>
            (item['function'] as Map<String, dynamic>)['name'] ==
            AiToolRegistry.getTasksByDate,
      );
      final parameters =
          (byDate['function'] as Map<String, dynamic>)['parameters']
              as Map<String, dynamic>;
      expect(parameters['required'], <String>['date']);
      expect(
        (parameters['properties'] as Map<String, dynamic>).containsKey('date'),
        isTrue,
      );
    });

    test('get_current_datetime 返回时区与当前时间', () async {
      final raw = await registry.execute(
        AiToolRegistry.getNameCurrentDatetime,
        '{}',
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['timezone'], env.timezoneService.name);
      expect(decoded['now'], isA<String>());
      expect(decoded['weekday'], startsWith('周'));
    });

    test('参数缺失时返回错误信息而非抛出异常', () async {
      final raw = await registry.execute(AiToolRegistry.getTasksByDate, '{}');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['error'], isNotNull);
    });

    test('未知工具返回错误说明', () async {
      final raw = await registry.execute('unknown_tool', '{}');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['error'], contains('不支持的工具'));
    });

    test('查询任务返回 count 与 tasks 结构', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'task-7', title: '工具任务');
      await seedInstance(
        id: 't-1',
        taskId: definition.id,
        title: '工具查询',
        reminderAt: now.add(const Duration(days: 1)),
      );

      final date = DateTimeUtils.formatDate(now.add(const Duration(days: 1)));
      final raw = await registry.execute(
        AiToolRegistry.getTasksByDate,
        jsonEncode(<String, String>{'date': date}),
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['count'], 1);
      expect((decoded['tasks'] as List<dynamic>).first['title'], '工具查询');
    });
  });
}
