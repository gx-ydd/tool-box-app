import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/services/image_preprocess_service.dart';
import '../../core/services/image_source_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/ocr_service.dart';
import '../../core/services/secure_storage_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/timezone_service.dart';
import '../../features/ai_assistant/data/dao/ai_task_operation_dao.dart';
import '../../features/ai_assistant/data/dao/chat_dao.dart';
import '../../features/ai_assistant/data/repositories/ai_config_repository.dart';
import '../../features/ai_assistant/domain/ai_chat_engine.dart';
import '../../features/ai_assistant/domain/ai_text_client.dart';
import '../../features/ai_assistant/domain/ai_tool_registry.dart';
import '../../features/ai_assistant/domain/local_task_query_service.dart';
import '../../features/ai_assistant/domain/openai_client.dart';
import '../../features/ai_assistant/domain/services/ai_operation_executor.dart';
import '../../features/ai_assistant/domain/services/ai_operation_validator.dart';
import '../../features/ai_assistant/domain/services/ai_task_operation_service.dart';
import '../../features/assets/data/dao/asset_dao.dart';
import '../../features/assets/data/dao/asset_import_batch_dao.dart';
import '../../features/assets/data/repositories/asset_repository.dart';
import '../../features/assets/domain/services/asset_ai_parser.dart';
import '../../features/assets/domain/services/asset_evidence_validator.dart';
import '../../features/assets/domain/services/asset_field_extractor.dart';
import '../../features/assets/domain/services/asset_import_service.dart';
import '../../features/assets/domain/services/asset_recognition_service.dart';
import '../../features/assets/domain/services/asset_task_link_service.dart';
import '../../features/tasks/data/dao/task_action_log_dao.dart';
import '../../features/tasks/data/dao/task_category_dao.dart';
import '../../features/tasks/data/dao/task_dao.dart';
import '../../features/tasks/data/dao/task_instance_dao.dart';
import '../../features/tasks/data/models/task_category.dart';
import '../../features/tasks/data/repositories/task_category_repository.dart';
import '../../features/tasks/data/repositories/task_repository.dart';
import '../../features/tasks/domain/services/recurrence_service.dart';
import '../../features/tasks/domain/services/reminder_scheduler.dart';
import '../../features/tasks/domain/services/reminder_strategy_service.dart';
import '../../features/tasks/domain/services/task_category_service.dart';
import '../../features/tasks/domain/services/task_change_notifier.dart';
import '../../features/tasks/domain/services/task_generation_service.dart';
import '../../features/tasks/domain/services/task_grouping_service.dart';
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

final Provider<TaskCategoryDao> taskCategoryDaoProvider =
    Provider<TaskCategoryDao>(
      (ref) => TaskCategoryDao(ref.watch(appDatabaseProvider).db),
    );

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
        categoryRepository: ref.watch(taskCategoryRepositoryProvider),
        reminderStrategy: ref.watch(reminderStrategyServiceProvider),
      ),
    );

final Provider<AiTaskOperationDao> aiTaskOperationDaoProvider =
    Provider<AiTaskOperationDao>(
      (ref) => AiTaskOperationDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<AiOperationValidator> aiOperationValidatorProvider =
    Provider<AiOperationValidator>(
      (ref) => AiOperationValidator(
        repository: ref.watch(taskRepositoryProvider),
        categoryService: ref.watch(taskCategoryServiceProvider),
        reminderStrategy: ref.watch(reminderStrategyServiceProvider),
      ),
    );

final Provider<AiOperationExecutor> aiOperationExecutorProvider =
    Provider<AiOperationExecutor>(
      (ref) => AiOperationExecutor(
        database: ref.watch(appDatabaseProvider),
        taskService: ref.watch(taskServiceProvider),
        generationService: ref.watch(taskGenerationServiceProvider),
        repository: ref.watch(taskRepositoryProvider),
        categoryService: ref.watch(taskCategoryServiceProvider),
        taskDao: ref.watch(taskDaoProvider),
        instanceDao: ref.watch(taskInstanceDaoProvider),
        logDao: ref.watch(taskActionLogDaoProvider),
        reminderScheduler: ref.watch(reminderSchedulerProvider),
        changeNotifier: ref.watch(taskChangeNotifierProvider),
        timezoneService: ref.watch(timezoneServiceProvider),
      ),
    );

final Provider<AiTaskOperationService> aiTaskOperationServiceProvider =
    Provider<AiTaskOperationService>(
      (ref) => AiTaskOperationService(
        dao: ref.watch(aiTaskOperationDaoProvider),
        executor: ref.watch(aiOperationExecutorProvider),
      ),
    );

final Provider<AiToolRegistry> aiToolRegistryProvider =
    Provider<AiToolRegistry>(
      (ref) => AiToolRegistry(
        queryService: ref.watch(localTaskQueryServiceProvider),
        validator: ref.watch(aiOperationValidatorProvider),
        operationService: ref.watch(aiTaskOperationServiceProvider),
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

// ---------------------------------------------------------------- 资产与 OCR

final Provider<ImageSourceService> imageSourceServiceProvider =
    Provider<ImageSourceService>((ref) => ImageSourceService());

final Provider<ImagePreprocessService> imagePreprocessServiceProvider =
    Provider<ImagePreprocessService>((ref) => const ImagePreprocessService());

/// 本地 OCR 服务。识别引擎为 ML Kit 中文模型，全程离线。
final Provider<OcrService> ocrServiceProvider = Provider<OcrService>((ref) {
  final service = OcrService(
    preprocess: ref.watch(imagePreprocessServiceProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final Provider<AssetDao> assetDaoProvider = Provider<AssetDao>(
  (ref) => AssetDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AssetImportBatchDao> assetImportBatchDaoProvider =
    Provider<AssetImportBatchDao>(
      (ref) => AssetImportBatchDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<AssetRepository> assetRepositoryProvider =
    Provider<AssetRepository>(
      (ref) => AssetRepository(
        dao: ref.watch(assetDaoProvider),
        batchDao: ref.watch(assetImportBatchDaoProvider),
      ),
    );

final Provider<AssetFieldExtractor> assetFieldExtractorProvider =
    Provider<AssetFieldExtractor>((ref) => const AssetFieldExtractor());

final Provider<AssetEvidenceValidator> assetEvidenceValidatorProvider =
    Provider<AssetEvidenceValidator>((ref) => const AssetEvidenceValidator());

/// 复用用户已配置的 OpenAI 兼容服务做一次性结构化分析。
final Provider<AiTextClient> aiTextClientProvider = Provider<AiTextClient>(
  (ref) => OpenAiTextClient(
    configRepository: ref.watch(aiConfigRepositoryProvider),
    client: ref.watch(openAiClientProvider),
  ),
);

final Provider<AssetAiParser> assetAiParserProvider = Provider<AssetAiParser>(
  (ref) => AssetAiParser(
    aiClient: ref.watch(aiTextClientProvider),
    evidenceValidator: ref.watch(assetEvidenceValidatorProvider),
    fieldExtractor: ref.watch(assetFieldExtractorProvider),
    timezoneService: ref.watch(timezoneServiceProvider),
  ),
);

final Provider<AssetRecognitionService> assetRecognitionServiceProvider =
    Provider<AssetRecognitionService>(
      (ref) => AssetRecognitionService(
        ocrService: ref.watch(ocrServiceProvider),
        aiParser: ref.watch(assetAiParserProvider),
        fieldExtractor: ref.watch(assetFieldExtractorProvider),
      ),
    );

final Provider<AssetImportService> assetImportServiceProvider =
    Provider<AssetImportService>(
      (ref) => AssetImportService(
        database: ref.watch(appDatabaseProvider),
        repository: ref.watch(assetRepositoryProvider),
      ),
    );

final Provider<AssetTaskLinkService> assetTaskLinkServiceProvider =
    Provider<AssetTaskLinkService>(
      (ref) => AssetTaskLinkService(
        taskService: ref.watch(taskServiceProvider),
        taskRepository: ref.watch(taskRepositoryProvider),
        assetRepository: ref.watch(assetRepositoryProvider),
        categoryService: ref.watch(taskCategoryServiceProvider),
        reminderStrategy: ref.watch(reminderStrategyServiceProvider),
        changeNotifier: ref.watch(taskChangeNotifierProvider),
      ),
    );
