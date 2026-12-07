import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tasks/data/models/task_category.dart';
import '../../features/tasks/data/repositories/task_category_repository.dart';
import '../../features/tasks/data/repositories/task_repository.dart';
import '../../features/tasks/domain/services/recurrence_service.dart';
import '../../features/tasks/domain/services/reminder_strategy_service.dart';
import '../../features/tasks/domain/services/task_category_service.dart';
import '../../features/tasks/domain/services/task_change_notifier.dart';
import '../../features/tasks/domain/services/task_generation_service.dart';
import '../../features/tasks/domain/services/task_grouping_service.dart';
import '../../features/tasks/domain/services/task_service.dart';
import 'core_providers.dart';
import 'database_providers.dart';
import 'notification_providers.dart';

/// 任务模块服务装配。
///
/// `TaskService` 是任务业务的唯一门面（页面、AI 工具、资产生成提醒都通过它），
/// 内部子服务不再单独对外暴露 Provider，避免出现多套事务边界。
final Provider<RecurrenceService> recurrenceServiceProvider =
    Provider<RecurrenceService>((ref) => const RecurrenceService());

final Provider<TaskCategoryRepository> taskCategoryRepositoryProvider =
    Provider<TaskCategoryRepository>(
      (ref) => TaskCategoryRepository(dao: ref.watch(taskCategoryDaoProvider)),
    );

final Provider<TaskCategoryService> taskCategoryServiceProvider =
    Provider<TaskCategoryService>(
      (ref) => TaskCategoryService(dao: ref.watch(taskCategoryDaoProvider)),
    );

/// 全部分类（含停用），管理页使用。
final FutureProvider<List<TaskCategory>> taskCategoriesProvider =
    FutureProvider<List<TaskCategory>>(
      (ref) => ref.watch(taskCategoryRepositoryProvider).all(),
    );

/// 仅启用分类，任务录入与 AI 工具使用。
final FutureProvider<List<TaskCategory>> enabledTaskCategoriesProvider =
    FutureProvider<List<TaskCategory>>(
      (ref) => ref.watch(taskCategoryRepositoryProvider).enabled(),
    );

final Provider<ReminderStrategyService> reminderStrategyServiceProvider =
    Provider<ReminderStrategyService>((ref) => const ReminderStrategyService());

final Provider<TaskGroupingService> taskGroupingServiceProvider =
    Provider<TaskGroupingService>((ref) => const TaskGroupingService());

/// 全局任务变更通知器，写操作完成后广播，页面据此重新查询数据库。
final Provider<TaskChangeNotifier> taskChangeNotifierProvider =
    Provider<TaskChangeNotifier>((ref) {
      final notifier = TaskChangeNotifier();
      ref.onDispose(notifier.dispose);
      return notifier;
    });

final Provider<TaskService> taskServiceProvider = Provider<TaskService>(
  (ref) => TaskService(
    database: ref.watch(appDatabaseProvider),
    taskDao: ref.watch(taskDaoProvider),
    instanceDao: ref.watch(taskInstanceDaoProvider),
    logDao: ref.watch(taskActionLogDaoProvider),
    recurrenceService: ref.watch(recurrenceServiceProvider),
    reminderScheduler: ref.watch(reminderSchedulerProvider),
    reconcileService: ref.watch(notificationReconcileServiceProvider),
    timezoneService: ref.watch(timezoneServiceProvider),
    categoryService: ref.watch(taskCategoryServiceProvider),
  ),
);

final Provider<TaskGenerationService> taskGenerationServiceProvider =
    Provider<TaskGenerationService>(
      (ref) => TaskGenerationService(
        database: ref.watch(appDatabaseProvider),
        taskDao: ref.watch(taskDaoProvider),
        instanceDao: ref.watch(taskInstanceDaoProvider),
        logDao: ref.watch(taskActionLogDaoProvider),
        reminderScheduler: ref.watch(reminderSchedulerProvider),
        categoryService: ref.watch(taskCategoryServiceProvider),
        reminderStrategy: ref.watch(reminderStrategyServiceProvider),
        timezoneService: ref.watch(timezoneServiceProvider),
      ),
    );

final Provider<TaskRepository> taskRepositoryProvider =
    Provider<TaskRepository>(
      (ref) => TaskRepository(
        taskDao: ref.watch(taskDaoProvider),
        instanceDao: ref.watch(taskInstanceDaoProvider),
        logDao: ref.watch(taskActionLogDaoProvider),
      ),
    );
