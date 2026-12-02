import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/tasks/data/models/reminder_unit.dart';
import 'package:zodiac/features/tasks/data/models/repeat_type.dart';
import 'package:zodiac/features/tasks/data/models/task_category.dart';
import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await createTestEnv();
  });

  tearDown(() async {
    await env.dispose();
  });

  TaskCategory categoryOf(List<TaskCategory> list, String id) =>
      list.firstWhere((item) => item.id == id);

  group('内置分类初始化', () {
    test('初始化写入 19 个内置分类且排序稳定', () async {
      final categories = await env.categoryService.list();
      expect(categories.length, 19);
      expect(categories.first.id, 'ssl_certificate');
      expect(categories.last.id, TaskCategory.otherId);
      expect(categories.last.defaultReminderUnit, ReminderUnit.none);
      // 排序号严格递增。
      for (var i = 1; i < categories.length; i++) {
        expect(
          categories[i].sortOrder,
          greaterThan(categories[i - 1].sortOrder),
        );
      }
    });

    test('重复初始化不会生成重复分类', () async {
      await env.categoryService.ensureSeeded();
      await env.categoryService.ensureSeeded();
      final categories = await env.categoryService.list();
      expect(categories.length, 19);
      expect(categories.map((item) => item.id).toSet().length, 19);
    });

    test('内置分类默认策略符合产品预设', () async {
      final categories = await env.categoryService.list();
      final ssl = categoryOf(categories, 'ssl_certificate');
      expect(ssl.defaultReminderValue, 3);
      expect(ssl.defaultReminderUnit, ReminderUnit.month);
      expect(ssl.defaultReminderHour, 9);
      expect(ssl.advanceReminderDays, 7);

      final server = categoryOf(categories, 'server_renewal');
      expect(server.defaultReminderUnit, ReminderUnit.year);

      final inspection = categoryOf(categories, 'server_inspection');
      expect(inspection.defaultReminderUnit, ReminderUnit.week);

      final backup = categoryOf(categories, 'data_backup_check');
      expect(backup.defaultReminderUnit, ReminderUnit.day);

      final drill = categoryOf(categories, 'disaster_recovery_drill');
      expect(drill.defaultReminderValue, 6);
    });
  });

  group('分类管理', () {
    test('新增自定义分类并出现在列表末尾', () async {
      final created = await env.categoryService.createCustom(
        name: '机房巡检',
        description: '每季度一次',
        defaultReminderValue: 3,
        defaultReminderUnit: ReminderUnit.month,
      );

      expect(created.isSystem, isFalse);
      expect(created.isEnabled, isTrue);
      final categories = await env.categoryService.list();
      expect(categories.last.id, created.id);
      expect(categories.length, 20);
    });

    test('分类名称重复时拒绝创建', () async {
      await env.categoryService.createCustom(name: '机房巡检');
      expect(
        () => env.categoryService.createCustom(name: '机房巡检'),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('已存在同名分类'),
          ),
        ),
      );
    });

    test('分类名称不能为空且长度受限', () async {
      expect(
        () => env.categoryService.createCustom(name: '   '),
        throwsA(isA<AppException>()),
      );
      expect(
        () => env.categoryService.createCustom(name: '一' * 21),
        throwsA(isA<AppException>()),
      );
    });

    test('「其他」分类不允许停用', () async {
      expect(
        () => env.categoryService.setEnabled(TaskCategory.otherId, false),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('需保持启用'),
          ),
        ),
      );
    });

    test('内置分类不允许删除', () async {
      expect(
        () => env.categoryService.delete('ssl_certificate'),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('不允许删除'),
          ),
        ),
      );
    });

    test('被任务使用的自定义分类不允许删除，可停用', () async {
      final category = await env.categoryService.createCustom(name: '临时分类');
      await env.service.createTask(
        title: '使用临时分类的任务',
        reminderAt: DateTime.now().add(const Duration(hours: 2)),
        repeatType: RepeatType.none,
        categoryId: category.id,
      );

      expect(
        () => env.categoryService.delete(category.id),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('无法删除'),
          ),
        ),
      );

      await env.categoryService.setEnabled(category.id, false);
      final updated = await env.categoryService.find(category.id);
      expect(updated!.isEnabled, isFalse);
      // 停用后不能用于新任务。
      expect(
        () => env.service.createTask(
          title: '停用分类任务',
          reminderAt: DateTime.now().add(const Duration(hours: 2)),
          repeatType: RepeatType.none,
          categoryId: category.id,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('恢复内置分类默认策略', () async {
      final original = (await env.categoryService.find('ssl_certificate'))!;
      await env.categoryService.update(
        original.copyWith(
          defaultReminderValue: () => 6,
          defaultReminderUnit: ReminderUnit.month,
        ),
      );

      final restored = await env.categoryService.resetStrategy(
        'ssl_certificate',
      );
      expect(restored.defaultReminderValue, 3);
      expect(restored.defaultReminderUnit, ReminderUnit.month);
      expect(restored.name, 'SSL 证书更换');
    });

    test('排序移动会交换相邻分类', () async {
      final before = await env.categoryService.list();
      await env.categoryService.move(before[1].id, up: true);
      final after = await env.categoryService.list();
      expect(after[0].id, before[1].id);
      expect(after[1].id, before[0].id);
    });

    test('分类改名不影响历史执行记录快照', () async {
      final category = await env.categoryService.createCustom(name: '旧名称');
      final definition = await env.service.createTask(
        title: '历史任务',
        reminderAt: DateTime.now().add(const Duration(hours: 3)),
        repeatType: RepeatType.none,
        categoryId: category.id,
      );
      final instances = await env.instanceDao.findByTask(definition.id);
      expect(instances.single.categoryNameSnapshot, '旧名称');

      final currentCategory = await env.categoryService.find(category.id);
      await env.categoryService.update(currentCategory!.copyWith(name: '新名称'));

      final reloaded = await env.instanceDao.findById(instances.single.id);
      expect(reloaded!.categoryNameSnapshot, '旧名称');
    });
  });

  group('提醒策略计算', () {
    test('SSL 证书更换：3 个月后 09:00', () async {
      final category = await env.categoryService.find('ssl_certificate');
      final reminder = env.reminderStrategy.defaultReminderAt(
        category,
        base: DateTime(2026, 12, 1, 15, 30),
      );
      expect(reminder, DateTime(2027, 3, 1, 9, 0));
    });

    test('服务器续费：1 年后 09:00', () async {
      final category = await env.categoryService.find('server_renewal');
      final reminder = env.reminderStrategy.defaultReminderAt(
        category,
        base: DateTime(2026, 12, 1, 10, 0),
      );
      expect(reminder, DateTime(2027, 12, 1, 9, 0));
    });

    test('服务器巡检：1 星期后 09:00', () async {
      final category = await env.categoryService.find('server_inspection');
      final reminder = env.reminderStrategy.defaultReminderAt(
        category,
        base: DateTime(2026, 12, 1, 10, 0),
      );
      expect(reminder, DateTime(2026, 12, 8, 9, 0));
    });

    test('月末收敛：1 月 31 日 + 1 个月为 2 月最后一天', () async {
      final category = await env.categoryService.createCustom(
        name: '月度检查',
        defaultReminderValue: 1,
        defaultReminderUnit: ReminderUnit.month,
      );
      expect(
        env.reminderStrategy.defaultReminderAt(
          category,
          base: DateTime(2027, 1, 31, 8, 0),
        ),
        DateTime(2027, 2, 28, 9, 0),
      );
    });

    test('闰年：1 月 31 日 + 1 个月为 2 月 29 日', () async {
      final category = await env.categoryService.createCustom(
        name: '闰年检查',
        defaultReminderValue: 1,
        defaultReminderUnit: ReminderUnit.month,
      );
      expect(
        env.reminderStrategy.defaultReminderAt(
          category,
          base: DateTime(2024, 1, 31, 8, 0),
        ),
        DateTime(2024, 2, 29, 9, 0),
      );
    });

    test('跨年：12 月 31 日 + 1 年为次年 12 月 31 日', () async {
      final category = await env.categoryService.find('domain_renewal');
      expect(
        env.reminderStrategy.defaultReminderAt(
          category,
          base: DateTime(2026, 12, 31, 8, 0),
        ),
        DateTime(2027, 12, 31, 9, 0),
      );
    });

    test('没有策略的分类返回 null，并给出可展示错误', () async {
      final other = await env.categoryService.find(TaskCategory.otherId);
      expect(
        env.reminderStrategy.defaultReminderAt(other, base: DateTime.now()),
        isNull,
      );
      expect(
        () => env.reminderStrategy.requireDefaultReminderAt(other),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('请手动选择提醒时间'),
          ),
        ),
      );
    });

    test('到期时间 + 提前天数计算提醒时间', () {
      final reminder = env.reminderStrategy.reminderForExpiry(
        expiresAt: DateTime(2027, 3, 1),
        advanceDays: 7,
      );
      expect(reminder, DateTime(2027, 2, 22, 9, 0));
    });

    test('分类策略修改后已创建任务时间保持不变', () async {
      final ssl = (await env.categoryService.find('ssl_certificate'))!;
      final reminder = env.reminderStrategy.defaultReminderAt(
        ssl,
        base: DateTime.now(),
      );
      final definition = await env.service.createTask(
        title: '证书任务',
        reminderAt: reminder!,
        repeatType: RepeatType.none,
        categoryId: 'ssl_certificate',
      );

      await env.categoryService.update(
        ssl.copyWith(
          defaultReminderValue: () => 1,
          defaultReminderUnit: ReminderUnit.month,
        ),
      );

      final reloaded = await env.taskDao.findById(definition.id);
      expect(
        reloaded!.initialReminderAt.toUtc().millisecondsSinceEpoch,
        definition.initialReminderAt.toUtc().millisecondsSinceEpoch,
      );
    });
  });
}
