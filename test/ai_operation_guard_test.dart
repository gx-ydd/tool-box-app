import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/ai_assistant/data/models/ai_task_operation.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_action_log.dart';
import 'package:zodiac/features/tasks/data/models/task_definition.dart';
import 'package:zodiac/features/tasks/data/models/task_instance.dart';

import 'helpers/test_env.dart';

/// V3.3.1：AI 操作计划的并发与版本保护。
void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<TaskDefinition> seedTask({
    String title = '巡检任务',
    RepeatType repeatType = RepeatType.none,
  }) {
    return env.service.createTask(
      title: title,
      reminderAt: DateTime.now().add(const Duration(days: 1)),
      repeatType: repeatType,
      repeatRule: repeatType == RepeatType.weekly
          ? RepeatRule.weekly(DateTime.now().weekday)
          : repeatType == RepeatType.monthly
          ? RepeatRule.monthly(DateTime.now().day)
          : null,
    );
  }

  Future<TaskInstance> instanceOf(String taskId) async {
    final instances = await env.repository.historyOfTask(taskId);
    return instances.first;
  }

  Future<AiTaskOperation> prepare(
    AiOperationType type,
    Map<String, dynamic> payload,
  ) {
    return env.aiOperationService.createPlan(
      type: type,
      payload: payload,
      sessionId: 'session',
      messageId: 'message',
    );
  }

  group('版本快照校验', () {
    test('准备后修改任务定义（整个周期）：拒绝执行', () async {
      final definition = await seedTask(repeatType: RepeatType.weekly);
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator.updateTask(
        <String, dynamic>{
          'instance_id': instance.id,
          'title': '新标题',
          'scope': 'series',
        },
      );
      final operation = await prepare(AiOperationType.updateTask, payload);

      // 用户在确认前只改了任务定义（不触碰执行记录）。
      final currentDefinition = (await env.repository.findDefinition(
        definition.id,
      ))!;
      await env.taskDao.update(
        currentDefinition.copyWith(
          title: '用户手动改的标题',
          updatedAt: DateTime.now().add(const Duration(seconds: 1)),
        ),
      );

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('任务定义已被修改'),
          ),
        ),
      );
      final reloaded = await env.repository.findDefinition(definition.id);
      expect(reloaded!.title, '用户手动改的标题');
    });

    test('准备后修改任务实例：拒绝执行', () async {
      final definition = await seedTask();
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator
          .updateTask(<String, dynamic>{
            'instance_id': instance.id,
            'reminder_at': DateTime.now()
                .add(const Duration(days: 2))
                .toIso8601String(),
            'scope': 'instance',
          });
      final operation = await prepare(AiOperationType.updateTask, payload);

      // 用户先手动改了提醒时间。
      await env.service.rescheduleInstance(
        instance.id,
        reminderAt: DateTime.now().add(const Duration(days: 3)),
      );

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('任务数据已发生变化'),
          ),
        ),
      );
    });

    test('缺少版本快照的旧计划：过期并拒绝执行', () async {
      final definition = await seedTask();
      final instance = await instanceOf(definition.id);
      // 手工构造历史格式计划（没有 target_updated_at）。
      final operation = await prepare(AiOperationType.completeTask, {
        'instance_id': instance.id,
        'task_id': definition.id,
        'title': instance.titleSnapshot,
      });
      expect(operation.hasRequiredSnapshot, isFalse);

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('缺少必要的版本信息'),
          ),
        ),
      );
      final reloaded = await env.aiOperationDao.findById(operation.id);
      expect(reloaded!.status, AiOperationStatus.expired);
      // 未修改业务数据。
      final current = await env.repository.findInstance(instance.id);
      expect(current!.isOpen, isTrue);
    });

    test('列表加载时自动过期缺少快照的旧计划', () async {
      final definition = await seedTask();
      final instance = await instanceOf(definition.id);
      final operation = await prepare(AiOperationType.snoozeTask, {
        'instance_id': instance.id,
        'option': 'tenMinutes',
      });

      final listed = await env.aiOperationService.listForMessage('message');
      expect(
        listed.single.status,
        AiOperationStatus.expired,
        reason: '旧计划不能停留在可执行状态',
      );
      expect(operation.id, listed.single.id);
    });

    test('计划过期后拒绝执行', () async {
      final definition = await seedTask();
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator.completeTask(
        <String, dynamic>{'instance_id': instance.id},
      );
      final operation = await prepare(AiOperationType.completeTask, payload);
      // 直接把计划改为已过期，模拟用户放着不确认超过 30 分钟。
      await env.database.db.update(
        'ai_task_operations',
        <String, Object?>{
          'expires_at': DateTime.now()
              .subtract(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[operation.id],
      );
      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('已过期'),
          ),
        ),
      );
    });
  });

  group('重复确认与并发', () {
    test('同一计划被两个界面同时确认：只执行一次', () async {
      final definition = await seedTask(title: '并发确认');
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator.completeTask(
        <String, dynamic>{'instance_id': instance.id},
      );
      final operation = await prepare(AiOperationType.completeTask, payload);

      final results = await Future.wait(<Future<Object?>>[
        env.aiOperationService
            .execute(operation)
            .then<Object?>((value) => value),
        env.aiOperationService
            .execute(operation)
            .then<Object?>((value) => value)
            .catchError((Object error) => error),
      ]);
      final failures = results.whereType<AppException>().toList();
      final successes = results.where((item) => item is! AppException);
      expect(successes.length, 1, reason: '只能有一次执行成功');
      expect(failures.length, 1);

      final current = await env.repository.findInstance(instance.id);
      expect(current!.status, TaskStatus.completed);
      final logs = await env.logDao.findByInstance(instance.id);
      expect(
        logs
            .where((item) => item.actionType == TaskActionType.completed)
            .length,
        1,
        reason: '完成动作只应记录一次',
      );
    });

    test('执行成功的计划再次确认：拒绝重复执行', () async {
      final definition = await seedTask(title: '重复确认');
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator.completeTask(
        <String, dynamic>{'instance_id': instance.id},
      );
      final operation = await prepare(AiOperationType.completeTask, payload);
      await env.aiOperationService.execute(operation);

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('已执行成功'),
          ),
        ),
      );
    });
  });

  group('批量操作逐目标校验', () {
    test('批次中某一任务被修改：整批拒绝，其他任务不变', () async {
      final definition = await seedTask(title: '批量删除源');
      final first = await instanceOf(definition.id);
      final second = await env.service.createTask(
        title: '批量删除另一条',
        reminderAt: DateTime.now().add(const Duration(days: 2)),
        repeatType: RepeatType.none,
      );
      final secondInstance = await instanceOf(second.id);

      final payload = await env.aiOperationValidator.batchDeleteTasks(
        <String, dynamic>{
          'instance_ids': <String>[first.id, secondInstance.id],
          'mode': 'cancel',
        },
      );
      final operation = await prepare(
        AiOperationType.batchDeleteTasks,
        payload,
      );

      // 只修改批次中的第二条。
      await env.service.rescheduleInstance(
        secondInstance.id,
        reminderAt: DateTime.now().add(const Duration(days: 5)),
      );

      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('任务数据已发生变化'),
          ),
        ),
      );
      expect((await env.repository.findInstance(first.id))!.isOpen, isTrue);
      expect(
        (await env.repository.findInstance(secondInstance.id))!.isOpen,
        isTrue,
      );
    });

    test('批次元素缺少版本快照时拒绝执行', () async {
      final definition = await seedTask(title: '批量缺快照');
      final first = await instanceOf(definition.id);
      final operation = await prepare(AiOperationType.batchDeleteTasks, {
        'items': <Map<String, dynamic>>[
          <String, dynamic>{'instance_id': first.id, 'title': '缺快照'},
        ],
        'mode': 'cancel',
      });
      expect(operation.hasRequiredSnapshot, isFalse);
      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(isA<AppException>()),
      );
      expect((await env.repository.findInstance(first.id))!.isOpen, isTrue);
    });
  });

  group('恢复备份不执行旧计划', () {
    test('待确认计划在恢复流程中被标记为过期', () async {
      // 该行为由业务备份恢复统一处理（见 business_backup_restore_test），
      // 这里验证模型层的判定：缺少快照 / 待确认计划不可直接执行。
      final definition = await seedTask();
      final instance = await instanceOf(definition.id);
      final payload = await env.aiOperationValidator.completeTask(
        <String, dynamic>{'instance_id': instance.id},
      );
      final operation = await prepare(AiOperationType.completeTask, payload);
      expect(operation.status, AiOperationStatus.pendingConfirmation);
      expect(operation.hasRequiredSnapshot, isTrue);
      // 计划本身合法，但恢复后目标数据可能变化：执行前仍需版本校验。
      await env.service.rescheduleInstance(
        instance.id,
        reminderAt: DateTime.now().add(const Duration(days: 9)),
      );
      await expectLater(
        env.aiOperationService.execute(operation),
        throwsA(isA<AppException>()),
      );
    });
  });
}
