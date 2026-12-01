import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/services/notification_service.dart';
import 'package:zodiac/core/services/timezone_service.dart';
import 'package:zodiac/features/tasks/data/dao/task_action_log_dao.dart';
import 'package:zodiac/features/tasks/data/dao/task_dao.dart';
import 'package:zodiac/features/tasks/data/dao/task_instance_dao.dart';
import 'package:zodiac/features/tasks/data/repositories/task_repository.dart';
import 'package:zodiac/features/tasks/domain/services/recurrence_service.dart';
import 'package:zodiac/features/tasks/domain/services/reminder_scheduler.dart';
import 'package:zodiac/features/tasks/domain/services/task_service.dart';

/// 测试用通知服务：只记录调度结果，不访问平台通道。
class FakeNotificationService extends NotificationService {
  FakeNotificationService({required super.timezoneService});

  final Map<int, DateTime> scheduled = <int, DateTime>{};
  final List<int> cancelled = <int>[];
  bool failNextSchedule = false;

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    required String instanceId,
  }) async {
    if (failNextSchedule) {
      failNextSchedule = false;
      throw const AppException(AppErrorType.unknown, '模拟调度失败');
    }
    scheduled[id] = when;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    cancelled.add(id);
  }

  @override
  Future<List<ScheduledNotificationInfo>> pendingNotifications() async {
    return scheduled.entries
        .map((entry) => ScheduledNotificationInfo(id: entry.key))
        .toList(growable: false);
  }

  @override
  Future<int> pendingCount() async => scheduled.length;
}

/// 单元测试环境：内存数据库 + 真实业务服务 + 假通知服务。
class TestEnv {
  TestEnv({
    required this.database,
    required this.taskDao,
    required this.instanceDao,
    required this.logDao,
    required this.notifications,
    required this.timezoneService,
    required this.service,
    required this.repository,
  });

  final AppDatabase database;
  final TaskDao taskDao;
  final TaskInstanceDao instanceDao;
  final TaskActionLogDao logDao;
  final FakeNotificationService notifications;
  final TimezoneService timezoneService;
  final TaskService service;
  final TaskRepository repository;

  Future<void> dispose() async {
    await database.close();
  }
}

/// 创建隔离的测试环境。
Future<TestEnv> createTestEnv() async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();

  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
  );

  final timezoneService = TimezoneService.forTesting('Asia/Shanghai');

  final taskDao = TaskDao(database.db);
  final instanceDao = TaskInstanceDao(database.db);
  final logDao = TaskActionLogDao(database.db);
  final notifications = FakeNotificationService(
    timezoneService: timezoneService,
  );

  final service = TaskService(
    database: database,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    recurrenceService: const RecurrenceService(),
    reminderScheduler: ReminderScheduler(
      instanceDao: instanceDao,
      logDao: logDao,
      notificationService: notifications,
    ),
    timezoneService: timezoneService,
  );

  final repository = TaskRepository(
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
  );

  return TestEnv(
    database: database,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    notifications: notifications,
    timezoneService: timezoneService,
    service: service,
    repository: repository,
  );
}
