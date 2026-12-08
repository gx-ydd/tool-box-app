import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_task_operation.dart';
import 'package:zodiac/features/ai_assistant/domain/ai_tool_registry.dart';
import 'package:zodiac/features/ai_assistant/domain/local_task_query_service.dart';
import 'package:zodiac/features/ai_assistant/domain/services/ai_task_operation_service.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/snooze_option.dart';
import 'package:zodiac/features/tasks/data/models/task_definition.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';
import 'package:zodiac/features/tasks/domain/services/recurrence_service.dart';
import 'helpers/test_env.dart';
import 'package:flutter/widgets.dart';
import 'package:zodiac/core/localization/app_l10n.dart';

void main() {
  // 断言针对中文文案：显式固定生效语言（默认回退英文）。
  setUp(() => AppL10n.debugLocale = const Locale('zh'));
  late TestEnv env;
  late LocalTaskQueryService queryService;
  late AiToolRegistry registry;

  setUp(() async {
    env = await createTestEnv();
    queryService = LocalTaskQueryService(
      repository: env.repository,
      recurrenceService: const RecurrenceService(),
      timezoneService: env.timezoneService,
      categoryRepository: env.categoryRepository,
      reminderStrategy: env.reminderStrategy,
    );
    registry = AiToolRegistry(
      queryService: queryService,
      validator: env.aiOperationValidator,
      operationService: env.aiOperationService,
    );
    registry.bindContext(
      const AiToolContext(sessionId: 'session-1', messageId: 'message-1'),
    );
  });

  tearDown(() async {
    registry.bindContext(null);
    await env.dispose();
  });

  Future<TaskDefinition> seedTask({
    required String id,
    required String title,
    RepeatType repeatType = RepeatType.none,
    RepeatRule? rule,
    String? description,
    String categoryId = 'database_inspection',
  }) async {
    final now = DateTime.now();
    final definition = TaskDefinition(
      id: id,
      title: title,
      description: description,
      categoryId: categoryId,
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
    String categoryId = 'database_inspection',
  }) async {
    final instance = TaskInstance(
      id: id,
      taskId: taskId,
      titleSnapshot: title,
      descriptionSnapshot: description,
      categoryId: categoryId,
      categoryNameSnapshot: '数据库巡检',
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

  Future<Map<String, dynamic>> call(
    String tool,
    Map<String, dynamic> args,
  ) async {
    final raw = await registry.execute(tool, jsonEncode(args));
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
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
      final seeded = definition.copyWith(initialReminderAt: nextWeek.toUtc());
      await env.taskDao.update(seeded);

      final start = DateTimeUtils.dateKey(now.add(const Duration(days: 1)));
      final end = DateTimeUtils.dateKey(now.add(const Duration(days: 30)));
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

    test('任务详情包含分类与操作历史', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'task-detail', title: '详情任务');
      await seedInstance(
        id: 'detail-1',
        taskId: definition.id,
        title: '详情任务',
        reminderAt: now.add(const Duration(hours: 3)),
      );

      final details = await queryService.taskDetails('detail-1');
      expect(details['category_id'], 'database_inspection');
      expect(details['category_name'], '数据库巡检');
      expect(details['history'], isA<List<dynamic>>());
    });
  });

  group('AI 工具注册表', () {
    test('工具声明包含查询与操作计划工具', () {
      final schemas = registry.schemas;
      final names = schemas
          .map(
            (item) =>
                (item['function'] as Map<String, dynamic>)['name'] as String,
          )
          .toSet();

      expect(names, contains(AiToolRegistry.getTaskCategories));
      expect(names, contains(AiToolRegistry.prepareCreateTask));
      expect(names, contains(AiToolRegistry.prepareBatchDeleteTasks));
      expect(names.length, greaterThan(15));

      final byDate = schemas.firstWhere(
        (item) =>
            (item['function'] as Map<String, dynamic>)['name'] ==
            AiToolRegistry.getTasksByDate,
      );
      final parameters =
          (byDate['function'] as Map<String, dynamic>)['parameters']
              as Map<String, dynamic>;
      expect(parameters['required'], <String>['date']);
    });

    test('get_current_datetime 返回时区与当前时间', () async {
      final decoded = await call(
        AiToolRegistry.getNameCurrentDatetime,
        <String, dynamic>{},
      );
      expect(decoded['timezone'], env.timezoneService.name);
      expect(decoded['now'], isA<String>());
      expect(decoded['weekday'], startsWith('周'));
    });

    test('参数缺失时返回错误信息而非抛出异常', () async {
      final decoded = await call(
        AiToolRegistry.getTasksByDate,
        <String, dynamic>{},
      );
      expect(decoded['error'], isNotNull);
    });

    test('未知工具返回错误说明', () async {
      final decoded = await call('unknown_tool', <String, dynamic>{});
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

      final date = DateTimeUtils.dateKey(now.add(const Duration(days: 1)));
      final decoded = await call(
        AiToolRegistry.getTasksByDate,
        <String, dynamic>{'date': date},
      );
      expect(decoded['count'], 1);
      expect((decoded['tasks'] as List<dynamic>).first['title'], '工具查询');
    });

    test('分类工具返回内置分类与默认策略', () async {
      final raw = await registry.execute(
        AiToolRegistry.getTaskCategories,
        '{}',
      );
      final list = jsonDecode(raw) as List<dynamic>;
      expect(list.length, greaterThanOrEqualTo(19));

      final ssl =
          list.firstWhere(
                (item) =>
                    (item as Map<String, dynamic>)['category_id'] ==
                    'ssl_certificate',
              )
              as Map<String, dynamic>;
      expect(ssl['name'], 'SSL 证书更换');
      expect(ssl['default_reminder_value'], 3);
      expect(ssl['default_reminder_unit'], 'month');
      expect(ssl['strategy_label'], '3 个月后 · 09:00');
    });

    test('分类默认提醒时间按当前时间计算', () async {
      final decoded = await call(
        AiToolRegistry.getCategoryDefaultReminder,
        <String, dynamic>{'id_or_name': 'SSL 证书更换'},
      );
      expect(decoded['has_default_strategy'], isTrue);
      expect(decoded['default_reminder_at'], isNotNull);
      final text = decoded['default_reminder_at'] as String;
      final expected = DateTimeUtils.addMonths(DateTime.now(), 3);
      expect(text, contains('09:00'));
      expect(text, contains('${expected.year}年${expected.month}月'));
    });
  });

  group('AI 操作计划', () {
    test('准备新增任务时使用分类默认策略且不写库', () async {
      final decoded = await call(AiToolRegistry.prepareCreateTask, {
        'title': '生产服务器 SSL 证书更换',
        'category_name': 'SSL 证书更换',
      });
      expect(decoded['status'], AiOperationStatus.pendingConfirmation.wire);
      final preview = decoded['preview'] as Map<String, dynamic>;
      expect(preview['reminder_source'], 'category_default');
      expect(preview['category_id'], 'ssl_certificate');

      // 计划阶段不应创建任何任务。
      expect(await env.repository.countAll(), 0);
      final operations = await env.aiOperationService.listForMessage(
        'message-1',
      );
      expect(operations.length, 1);
      expect(operations.single.type, AiOperationType.createTask);
    });

    test('用户明确指定时间时覆盖分类默认策略', () async {
      final explicit = DateTime.now().add(const Duration(days: 10));
      final decoded =
          await call(AiToolRegistry.prepareCreateTask, <String, dynamic>{
            'title': '手动指定时间',
            'category_name': 'SSL 证书更换',
            'reminder_at': DateTimeUtils.formatIsoLocal(explicit),
          });
      final preview = decoded['preview'] as Map<String, dynamic>;
      expect(preview['reminder_source'], 'user');
      expect(
        DateTime.parse(preview['reminder_at'] as String).day,
        explicit.day,
      );
    });

    test('确认后执行新增计划，且不能重复执行', () async {
      await call(AiToolRegistry.prepareCreateTask, <String, dynamic>{
        'title': '数据库巡检任务',
        'category_name': '数据库巡检',
      });
      final operations = await env.aiOperationService.listForMessage(
        'message-1',
      );
      final executed = await env.aiOperationService.execute(operations.single);
      expect(executed.status, AiOperationStatus.success);
      expect(await env.repository.countAll(), 1);

      final stored = await env.aiOperationDao.findById(operations.single.id);
      expect(stored!.status, AiOperationStatus.success);

      await expectLater(
        env.aiOperationService.execute(operations.single),
        throwsA(isA<AppException>()),
      );
      expect(await env.repository.countAll(), 1);
    });

    test('取消计划后不修改任何业务数据', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'cancel-task', title: '待取消');
      await seedInstance(
        id: 'cancel-1',
        taskId: definition.id,
        title: '待取消',
        reminderAt: now.add(const Duration(hours: 2)),
      );

      await call(AiToolRegistry.prepareDeleteTask, <String, dynamic>{
        'instance_id': 'cancel-1',
      });
      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;
      await env.aiOperationService.cancel(operation);

      final instance = await env.repository.findInstance('cancel-1');
      expect(instance!.status, TaskStatus.pending);
    });

    test('操作计划过期后拒绝执行', () async {
      final shortLived = AiTaskOperationService(
        dao: env.aiOperationDao,
        executor: env.aiOperationExecutor,
        ttl: const Duration(seconds: -1),
      );
      final plan = await shortLived.createPlan(
        type: AiOperationType.completeTask,
        payload: <String, dynamic>{'instance_id': 'missing'},
        sessionId: 'session-1',
        messageId: 'message-1',
      );

      await expectLater(
        shortLived.execute(plan),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('过期'),
          ),
        ),
      );
      final stored = await env.aiOperationDao.findById(plan.id);
      expect(stored!.status, AiOperationStatus.expired);
    });

    test('目标任务被并发修改时拒绝执行', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'concurrent', title: '并发任务');
      await seedInstance(
        id: 'concurrent-1',
        taskId: definition.id,
        title: '并发任务',
        reminderAt: now.add(const Duration(hours: 2)),
      );

      await call(AiToolRegistry.prepareCompleteTask, <String, dynamic>{
        'instance_id': 'concurrent-1',
      });
      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;

      // 模拟用户在页面中先做了延迟操作。
      await env.service.snoozeInstance('concurrent-1', SnoozeOption.oneHour);

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('发生变化'),
          ),
        ),
      );
      final stored = await env.aiOperationDao.findById(operation.id);
      expect(stored!.status, AiOperationStatus.failed);
    });

    test('完成并生成下次待办在一个计划内完成', () async {
      final now = DateTime.now();
      final definition = await seedTask(
        id: 'gen-task',
        title: 'SSL 证书更换',
        categoryId: 'ssl_certificate',
      );
      await seedInstance(
        id: 'gen-1',
        taskId: definition.id,
        title: 'SSL 证书更换',
        reminderAt: now.add(const Duration(minutes: 30)),
        categoryId: 'ssl_certificate',
      );

      final decoded = await call(
        AiToolRegistry.prepareCompleteAndCreateNext,
        <String, dynamic>{'instance_id': 'gen-1'},
      );
      expect(decoded['operation_type'], 'complete_and_create_next');

      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;
      final result = await env.aiOperationService.execute(operation);

      final source = await env.repository.findInstance('gen-1');
      expect(source!.status, TaskStatus.completed);

      final newInstanceId = result.resultPayload!['new_instance_id'] as String;
      final created = await env.repository.findInstance(newInstanceId);
      expect(created!.status, TaskStatus.pending);
      expect(created.categoryId, 'ssl_certificate');
      expect(
        created.reminderAt.toLocal().isAfter(now.add(const Duration(days: 80))),
        isTrue,
      );
      expect(
        env.notifications.scheduled.values.length,
        greaterThanOrEqualTo(1),
      );
    });

    test('延迟计划复用现有延迟选项', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'snooze-task', title: '延迟任务');
      await seedInstance(
        id: 'snooze-1',
        taskId: definition.id,
        title: '延迟任务',
        reminderAt: now.add(const Duration(minutes: 10)),
      );

      await call(AiToolRegistry.prepareSnoozeTask, <String, dynamic>{
        'instance_id': 'snooze-1',
        'option': '1h',
      });
      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;
      await env.aiOperationService.execute(operation);

      final instance = await env.repository.findInstance('snooze-1');
      expect(instance!.status, TaskStatus.snoozed);
      expect(instance.snoozeCount, 1);
    });

    test('批量新增在事务内完成，校验失败时不写入任何数据', () async {
      await call(AiToolRegistry.prepareBatchCreateTasks, <String, dynamic>{
        'tasks': <Map<String, dynamic>>[
          <String, dynamic>{'title': '任务 A', 'category_name': '服务器巡检'},
          <String, dynamic>{'title': '任务 B', 'category_name': '数据备份检查'},
        ],
      });
      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;
      final result = await env.aiOperationService.execute(operation);
      expect(result.resultPayload!['count'], 2);
      expect(await env.repository.countAll(), 2);

      final failed = await call(
        AiToolRegistry.prepareBatchCreateTasks,
        <String, dynamic>{
          'tasks': <Map<String, dynamic>>[
            <String, dynamic>{'title': '任务 C', 'category_name': '服务器巡检'},
            <String, dynamic>{
              'title': '任务 D',
              'category_name': '服务器巡检',
              'reminder_at': '2000-01-01 09:00',
            },
          ],
        },
      );
      // 校验阶段直接返回错误，不会产生计划。
      expect(failed['error'], isNotNull);
      expect(await env.repository.countAll(), 2);
    });

    test('批量删除需要独立确认', () async {
      final now = DateTime.now();
      final definition = await seedTask(id: 'batch-del', title: '批量删除');
      for (var i = 0; i < 2; i++) {
        await seedInstance(
          id: 'bd-$i',
          taskId: definition.id,
          title: '待删除 $i',
          reminderAt: now.add(Duration(hours: i + 1)),
        );
      }

      await call(AiToolRegistry.prepareBatchDeleteTasks, <String, dynamic>{
        'instance_ids': <String>['bd-0', 'bd-1'],
      });
      final operation = (await env.aiOperationService.listForMessage(
        'message-1',
      )).single;
      expect(operation.type, AiOperationType.batchDeleteTasks);

      expect(
        (await env.repository.findInstance('bd-0'))!.status,
        TaskStatus.pending,
      );

      await env.aiOperationService.execute(operation);
      expect(
        (await env.repository.findInstance('bd-0'))!.status,
        TaskStatus.cancelled,
      );
      expect(
        (await env.repository.findInstance('bd-1'))!.status,
        TaskStatus.cancelled,
      );
    });

    test('没有绑定上下文时拒绝生成计划', () async {
      registry.bindContext(null);
      final decoded = await call(AiToolRegistry.prepareCreateTask, {
        'title': '无上下文',
      });
      expect(decoded['error'], contains('未绑定'));
    });
  });
}
