import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/secure_storage_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/timezone_service.dart';
import '../../features/ai_assistant/data/dao/chat_dao.dart';
import '../../features/ai_assistant/data/repositories/ai_config_repository.dart';
import '../../features/ai_assistant/domain/ai_chat_engine.dart';
import '../../features/ai_assistant/domain/ai_tool_registry.dart';
import '../../features/ai_assistant/domain/local_task_query_service.dart';
import '../../features/ai_assistant/domain/openai_client.dart';
import '../../features/tasks/data/dao/task_action_log_dao.dart';
import '../../features/tasks/data/dao/task_dao.dart';
import '../../features/tasks/data/dao/task_instance_dao.dart';
import '../../features/tasks/data/repositories/task_repository.dart';
import '../../features/tasks/domain/services/recurrence_service.dart';
import '../../features/tasks/domain/services/reminder_scheduler.dart';
import '../../features/tasks/domain/services/task_service.dart';

/// 基础设施依赖。
///
/// 需要在 `main` 中完成异步初始化后，通过 `ProviderScope.overrides` 注入：
/// 数据库、时区服务、本地配置存储、安全存储、通知服务。
final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw StateError('appDatabaseProvider 必须在 main 中注入'),
);

final Provider<TimezoneService> timezoneServiceProvider =
    Provider<TimezoneService>(
      (ref) => throw StateError('timezoneServiceProvider 必须在 main 中注入'),
    );

final Provider<StorageService> storageServiceProvider =
    Provider<StorageService>(
      (ref) => throw StateError('storageServiceProvider 必须在 main 中注入'),
    );

final Provider<SecureStorageService> secureStorageServiceProvider =
    Provider<SecureStorageService>((ref) => SecureStorageService());

final Provider<NotificationService> notificationServiceProvider =
    Provider<NotificationService>(
      (ref) => throw StateError('notificationServiceProvider 必须在 main 中注入'),
    );

// ---------------------------------------------------------------- 任务相关

final Provider<TaskDao> taskDaoProvider = Provider<TaskDao>(
  (ref) => TaskDao(ref.watch(appDatabaseProvider).db),
);

final Provider<TaskInstanceDao> taskInstanceDaoProvider =
    Provider<TaskInstanceDao>(
      (ref) => TaskInstanceDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<TaskActionLogDao> taskActionLogDaoProvider =
    Provider<TaskActionLogDao>(
      (ref) => TaskActionLogDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<RecurrenceService> recurrenceServiceProvider =
    Provider<RecurrenceService>((ref) => const RecurrenceService());

final Provider<ReminderScheduler> reminderSchedulerProvider =
    Provider<ReminderScheduler>(
      (ref) => ReminderScheduler(
        instanceDao: ref.watch(taskInstanceDaoProvider),
        logDao: ref.watch(taskActionLogDaoProvider),
        notificationService: ref.watch(notificationServiceProvider),
      ),
    );

final Provider<TaskService> taskServiceProvider = Provider<TaskService>(
  (ref) => TaskService(
    database: ref.watch(appDatabaseProvider),
    taskDao: ref.watch(taskDaoProvider),
    instanceDao: ref.watch(taskInstanceDaoProvider),
    logDao: ref.watch(taskActionLogDaoProvider),
    recurrenceService: ref.watch(recurrenceServiceProvider),
    reminderScheduler: ref.watch(reminderSchedulerProvider),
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

// ---------------------------------------------------------------- AI 相关

final Provider<ChatDao> chatDaoProvider = Provider<ChatDao>(
  (ref) => ChatDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AiConfigRepository> aiConfigRepositoryProvider =
    Provider<AiConfigRepository>(
      (ref) => AiConfigRepository(
        storage: ref.watch(storageServiceProvider),
        secureStorage: ref.watch(secureStorageServiceProvider),
      ),
    );

final Provider<OpenAiClient> openAiClientProvider = Provider<OpenAiClient>(
  (ref) => OpenAiClient(),
);

final Provider<LocalTaskQueryService> localTaskQueryServiceProvider =
    Provider<LocalTaskQueryService>(
      (ref) => LocalTaskQueryService(
        repository: ref.watch(taskRepositoryProvider),
        recurrenceService: ref.watch(recurrenceServiceProvider),
        timezoneService: ref.watch(timezoneServiceProvider),
      ),
    );

final Provider<AiToolRegistry> aiToolRegistryProvider =
    Provider<AiToolRegistry>(
      (ref) => AiToolRegistry(
        queryService: ref.watch(localTaskQueryServiceProvider),
      ),
    );

final Provider<AiChatEngine> aiChatEngineProvider = Provider<AiChatEngine>(
  (ref) => AiChatEngine(
    client: ref.watch(openAiClientProvider),
    toolRegistry: ref.watch(aiToolRegistryProvider),
    queryService: ref.watch(localTaskQueryServiceProvider),
  ),
);

/// 当前通知权限状态，供首页横幅与设置页展示。
final FutureProvider<NotificationPermissionStatus> notificationStatusProvider =
    FutureProvider<NotificationPermissionStatus>(
      (ref) => ref.watch(notificationServiceProvider).permissionStatus(),
    );
