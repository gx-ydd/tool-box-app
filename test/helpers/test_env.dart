import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/constants/storage_keys.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/services/notification_service.dart';
import 'package:zodiac/core/services/timezone_service.dart';
import 'package:zodiac/features/tasks/data/dao/task_action_log_dao.dart';
import 'package:zodiac/features/tasks/data/dao/task_category_dao.dart';
import 'package:zodiac/features/tasks/data/dao/task_dao.dart';
import 'package:zodiac/features/tasks/data/dao/task_instance_dao.dart';
import 'package:zodiac/features/tasks/data/repositories/task_category_repository.dart';
import 'package:zodiac/features/tasks/data/repositories/task_repository.dart';
import 'package:zodiac/features/tasks/domain/services/recurrence_service.dart';
import 'package:zodiac/features/tasks/domain/services/reminder_scheduler.dart';
import 'package:zodiac/features/tasks/domain/services/reminder_strategy_service.dart';
import 'package:zodiac/features/tasks/domain/services/task_category_service.dart';
import 'package:zodiac/features/tasks/domain/services/task_generation_service.dart';
import 'package:zodiac/features/tasks/domain/services/task_service.dart';
import 'package:zodiac/features/ai_assistant/data/dao/ai_task_operation_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_document_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_relation_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_version_dao.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_category_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_document_service.dart';
import 'package:zodiac/features/ai_assistant/domain/services/ai_operation_executor.dart';
import 'package:zodiac/features/ai_assistant/domain/services/ai_operation_validator.dart';
import 'package:zodiac/features/ai_assistant/domain/services/ai_task_operation_service.dart';
import 'package:zodiac/core/services/storage_service.dart';
import 'package:zodiac/features/tasks/domain/services/notification_reconcile_service.dart';
import 'package:zodiac/features/tasks/domain/services/task_change_notifier.dart';

/// 测试用通知服务：只记录调度结果，不访问平台通道。
class FakeNotificationService extends NotificationService {
  FakeNotificationService({required super.timezoneService});

  final Map<int, DateTime> scheduled = <int, DateTime>{};

  /// 通知 ID -> 执行记录 ID（插件 pending payload）。
  final Map<int, String> scheduledPayloads = <int, String>{};
  final List<int> cancelled = <int>[];
  final List<String> overdueSummaries = <String>[];
  int testNotifications = 0;
  bool failNextSchedule = false;
  bool exactAllowed = true;

  /// 每次成功注册后的回调：测试可在此切换语言，构造「同步过程中语言又变了」。
  void Function(int id)? onSchedule;

  /// `pendingNotifications` 被调用次数（每轮对账调用一次，用于统计轮数）。
  int pendingQueries = 0;

  @override
  Future<bool> schedule({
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
    scheduledPayloads[id] = instanceId;
    onSchedule?.call(id);
    return exactAllowed;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    scheduledPayloads.remove(id);
    cancelled.add(id);
  }

  @override
  Future<List<ScheduledNotificationInfo>> pendingNotifications() async {
    pendingQueries++;
    return scheduled.entries
        .map(
          (entry) => ScheduledNotificationInfo(
            id: entry.key,
            payload: scheduledPayloads[entry.key],
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<int> pendingCount() async => scheduled.length;

  @override
  Future<bool> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<void> showTestNotification() async {
    testNotifications++;
  }

  @override
  Future<void> showOverdueSummary({required int count}) async {
    overdueSummaries.add('$count');
  }
}

/// 单元测试环境：内存数据库 + 真实业务服务 + 假通知服务。
class TestEnv {
  TestEnv({
    required this.database,
    required this.taskDao,
    required this.instanceDao,
    required this.logDao,
    required this.categoryDao,
    required this.categoryService,
    required this.categoryRepository,
    required this.reminderStrategy,
    required this.generationService,
    required this.notifications,
    required this.timezoneService,
    required this.service,
    required this.repository,
    required this.aiOperationDao,
    required this.aiOperationValidator,
    required this.aiOperationExecutor,
    required this.aiOperationService,
    required this.changeNotifier,
    required this.storageService,
    required this.reconcileService,
  });

  final AppDatabase database;
  final TaskDao taskDao;
  final TaskInstanceDao instanceDao;
  final TaskActionLogDao logDao;
  final TaskCategoryDao categoryDao;
  final TaskCategoryService categoryService;
  final TaskCategoryRepository categoryRepository;
  final ReminderStrategyService reminderStrategy;
  final TaskGenerationService generationService;
  final FakeNotificationService notifications;
  final TimezoneService timezoneService;
  final TaskService service;
  final TaskRepository repository;
  final AiTaskOperationDao aiOperationDao;
  final AiOperationValidator aiOperationValidator;
  final AiOperationExecutor aiOperationExecutor;
  final AiTaskOperationService aiOperationService;
  final TaskChangeNotifier changeNotifier;
  final StorageService storageService;
  final NotificationReconcileService reconcileService;

  Future<void> dispose() async {
    changeNotifier.dispose();
    await database.close();
  }
}

/// 创建隔离的测试环境。
Future<TestEnv> createTestEnv() async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();
  // 通知对账会把"最近同步时间"写入 shared_preferences，测试中使用内存实现。
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: inMemoryDatabasePath,
  );

  final timezoneService = TimezoneService.forTesting('Asia/Shanghai');

  final taskDao = TaskDao(database.db);
  final instanceDao = TaskInstanceDao(database.db);
  final logDao = TaskActionLogDao(database.db);
  final categoryDao = TaskCategoryDao(database.db);
  final categoryService = TaskCategoryService(dao: categoryDao);
  await categoryService.ensureSeeded();
  const reminderStrategy = ReminderStrategyService();
  final notifications = FakeNotificationService(
    timezoneService: timezoneService,
  );
  final reminderScheduler = ReminderScheduler(
    instanceDao: instanceDao,
    logDao: logDao,
    notificationService: notifications,
  );

  final storageService = await StorageService.create();
  // 语言标记默认视为「已按当前语言同步」：大多数用例不关心首次语言同步，
  // 统一预置可避免每轮对账都被当成语言变化而重排通知。
  // 语言相关用例会自行改写或清空该标记（F06）。
  await storageService.setString(
    StorageKeys.notificationLocaleTag,
    AppL10n.locale.toLanguageTag(),
  );
  final reconcileService = NotificationReconcileService(
    instanceDao: instanceDao,
    scheduler: reminderScheduler,
    notificationService: notifications,
    storageService: storageService,
  );

  final service = TaskService(
    database: database,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    recurrenceService: const RecurrenceService(),
    reminderScheduler: reminderScheduler,
    reconcileService: reconcileService,
    timezoneService: timezoneService,
    categoryService: categoryService,
  );

  final generationService = TaskGenerationService(
    database: database,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    reminderScheduler: reminderScheduler,
    categoryService: categoryService,
    reminderStrategy: reminderStrategy,
    timezoneService: timezoneService,
  );

  final repository = TaskRepository(
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
  );

  final changeNotifier = TaskChangeNotifier();
  final aiOperationDao = AiTaskOperationDao(database.db);
  final aiOperationValidator = AiOperationValidator(
    repository: repository,
    categoryService: categoryService,
    reminderStrategy: reminderStrategy,
  );
  // 知识库服务（AI 写入知识时需要）。
  final knowledgeCategoryDao = KnowledgeCategoryDao(database.db);
  final knowledgeDocumentDao = KnowledgeDocumentDao(database.db);
  final knowledgeTagDao = KnowledgeTagDao(database.db);
  final knowledgeVersionDao = KnowledgeVersionDao(database.db);
  final knowledgeDraftDao = KnowledgeDraftDao(database.db);
  final knowledgeAttachmentDao = KnowledgeAttachmentDao(database.db);
  final knowledgeRelationDao = KnowledgeRelationDao(database.db);
  final knowledgeCategoryService = KnowledgeCategoryService(
    categoryDao: knowledgeCategoryDao,
    documentDao: knowledgeDocumentDao,
  );
  final knowledgeDocumentService = KnowledgeDocumentService(
    database: database,
    documentDao: knowledgeDocumentDao,
    categoryService: knowledgeCategoryService,
    categoryDao: knowledgeCategoryDao,
    tagDao: knowledgeTagDao,
    versionDao: knowledgeVersionDao,
    draftDao: knowledgeDraftDao,
    attachmentDao: knowledgeAttachmentDao,
    versionRetention: () => 20,
  );
  final aiOperationExecutor = AiOperationExecutor(
    database: database,
    taskService: service,
    generationService: generationService,
    repository: repository,
    categoryService: categoryService,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    reminderScheduler: reminderScheduler,
    changeNotifier: changeNotifier,
    timezoneService: timezoneService,
    knowledgeDocumentService: knowledgeDocumentService,
    knowledgeRelationDao: knowledgeRelationDao,
  );
  final aiOperationService = AiTaskOperationService(
    dao: aiOperationDao,
    executor: aiOperationExecutor,
  );

  return TestEnv(
    database: database,
    taskDao: taskDao,
    instanceDao: instanceDao,
    logDao: logDao,
    categoryDao: categoryDao,
    categoryService: categoryService,
    categoryRepository: TaskCategoryRepository(dao: categoryDao),
    reminderStrategy: reminderStrategy,
    generationService: generationService,
    notifications: notifications,
    timezoneService: timezoneService,
    service: service,
    repository: repository,
    aiOperationDao: aiOperationDao,
    aiOperationValidator: aiOperationValidator,
    aiOperationExecutor: aiOperationExecutor,
    aiOperationService: aiOperationService,
    changeNotifier: changeNotifier,
    storageService: storageService,
    reconcileService: reconcileService,
  );
}
