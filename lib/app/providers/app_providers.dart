import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/security/biometric_service.dart';
import '../../core/security/encryption_service.dart';
import '../../core/security/secure_clipboard_service.dart';
import '../../core/services/app_settings_service.dart';
import '../../core/services/file_storage_service.dart';
import '../../core/services/image_preprocess_service.dart';
import '../../core/services/image_source_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/ocr_service.dart';
import '../../core/services/qr_scan_service.dart';
import '../../core/services/secure_storage_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/storage_usage_service.dart';
import '../../core/services/system_settings_service.dart';
import '../../core/services/temp_file_service.dart';
import '../../core/services/timezone_service.dart';
import '../../features/authenticator/data/dao/asset_mfa_relation_dao.dart';
import '../../features/authenticator/data/dao/mfa_account_dao.dart';
import '../../features/authenticator/data/dao/mfa_category_dao.dart';
import '../../features/authenticator/domain/services/mfa_account_service.dart';
import '../../features/authenticator/domain/services/mfa_backup_service.dart';
import '../../features/authenticator/domain/services/mfa_category_service.dart';
import '../../features/authenticator/domain/services/mfa_lock_service.dart';
import '../../features/authenticator/domain/services/mfa_secret_store.dart';
import '../../features/authenticator/domain/services/totp_service.dart';
import '../../features/ai_assistant/data/dao/ai_task_operation_dao.dart';
import '../../features/ai_assistant/data/dao/chat_dao.dart';
import '../../features/ai_assistant/data/repositories/ai_config_repository.dart';
import '../../features/ai_assistant/domain/ai_chat_engine.dart';
import '../../features/ai_assistant/domain/ai_tool_registry.dart';
import '../../features/ai_assistant/domain/knowledge/ai_knowledge_query_service.dart';
import '../../features/ai_assistant/domain/knowledge/ai_knowledge_validator.dart';
import '../../features/ai_assistant/domain/local_task_query_service.dart';
import '../../features/ai_assistant/domain/openai_client.dart';
import '../../features/ai_assistant/domain/services/ai_operation_executor.dart';
import '../../features/ai_assistant/domain/services/ai_operation_validator.dart';
import '../../features/ai_assistant/domain/services/ai_task_operation_service.dart';
import '../../features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_category_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_document_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_relation_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import '../../features/knowledge_base/data/dao/knowledge_version_dao.dart';
import '../../features/knowledge_base/domain/services/knowledge_attachment_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_category_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_document_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_search_service.dart';
import '../../features/knowledge_base/domain/services/knowledge_shortcut_service.dart';
import '../../features/backup/domain/services/business_backup_service.dart';
import '../../features/ssl_checker/data/dao/ssl_record_dao.dart';
import '../../features/ssl_checker/domain/services/ssl_asset_service.dart';
import '../../features/ssl_checker/domain/services/ssl_checker_service.dart';
import '../../features/toolbox/domain/dns_resolver.dart';
import '../../features/toolbox/domain/network_probe_service.dart';
import '../../features/toolbox/domain/password_generator.dart';
import '../../features/workspace/domain/tool_preference_service.dart';
import '../../features/workspace/domain/workspace_shortcut_service.dart';
import '../../features/assets/data/dao/asset_dao.dart';
import '../../features/assets/data/dao/asset_import_batch_dao.dart';
import '../../features/assets/data/repositories/asset_repository.dart';
import '../../features/assets/domain/services/asset_ai_batch_processor.dart';
import '../../features/assets/domain/services/asset_ai_client.dart';
import '../../features/assets/domain/services/asset_ai_diagnostics.dart';
import '../../features/assets/domain/services/asset_ai_parser.dart';
import '../../features/assets/domain/services/asset_ai_budget.dart';
import '../../features/assets/domain/services/asset_evidence_validator.dart';
import '../../features/assets/domain/services/asset_field_extractor.dart';
import '../../features/assets/domain/services/asset_import_service.dart';
import '../../features/assets/domain/services/asset_local_parser.dart';
import '../../features/assets/domain/services/asset_recognition_service.dart';
import '../../features/assets/domain/services/asset_result_merger.dart';
import '../../features/assets/domain/services/asset_task_link_service.dart';
import '../../features/assets/domain/services/ocr_data_optimizer.dart';
import '../../features/tasks/data/dao/task_action_log_dao.dart';
import '../../features/tasks/data/dao/task_category_dao.dart';
import '../../features/tasks/data/dao/task_dao.dart';
import '../../features/tasks/data/dao/task_instance_dao.dart';
import '../../features/tasks/data/models/task_category.dart';
import '../../features/tasks/data/repositories/task_category_repository.dart';
import '../../features/tasks/data/repositories/task_repository.dart';
import '../../features/tasks/domain/services/notification_reconcile_service.dart';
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

/// 系统设置跳转与电池优化/后台限制检测（原生 MethodChannel）。
final Provider<SystemSettingsService> systemSettingsServiceProvider =
    Provider<SystemSettingsService>((ref) => const SystemSettingsService());

/// 非敏感应用配置（V3.2.0 工作台、知识库、MFA、网络与备份偏好）。
final Provider<AppSettingsService> appSettingsServiceProvider =
    Provider<AppSettingsService>(
      (ref) => AppSettingsService(ref.watch(storageServiceProvider)),
    );

/// 应用私有文件存储（知识附件、备份文件）。
final Provider<FileStorageService> fileStorageServiceProvider =
    Provider<FileStorageService>((ref) => FileStorageService());

/// 缓存目录临时图片管理（OCR 中间图、裁剪输出）。
///
/// 使用进程内单例：清理时需要知道哪些文件正被识别流程使用。
final Provider<TempFileService> tempFileServiceProvider =
    Provider<TempFileService>((ref) => TempFileService());

/// 存储占用统计与安全清理（设置页「存储空间」）。
final Provider<StorageUsageService> storageUsageServiceProvider =
    Provider<StorageUsageService>(
      (ref) => StorageUsageService(
        database: ref.watch(appDatabaseProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        tempFiles: ref.watch(tempFileServiceProvider),
      ),
    );

/// 认证加密服务（AES-256-GCM + PBKDF2）。
final Provider<EncryptionService> encryptionServiceProvider =
    Provider<EncryptionService>((ref) => EncryptionService());

/// 本地身份验证（指纹 / Face ID / 设备凭证）。
final Provider<LocalAuthenticator> localAuthenticatorProvider =
    Provider<LocalAuthenticator>((ref) => BiometricService());

/// 敏感剪贴板：复制后自动清理，且不会覆盖用户后续复制的内容。
final Provider<SecureClipboardService> secureClipboardServiceProvider =
    Provider<SecureClipboardService>((ref) {
      final service = SecureClipboardService();
      ref.onDispose(service.dispose);
      return service;
    });

/// 本机二维码识别（ML Kit 条码识别）。
final Provider<QrScanService> qrScanServiceProvider = Provider<QrScanService>((
  ref,
) {
  final service = QrScanService();
  ref.onDispose(service.dispose);
  return service;
});

// ---------------------------------------------------------------- MFA

final Provider<MfaCategoryDao> mfaCategoryDaoProvider =
    Provider<MfaCategoryDao>(
      (ref) => MfaCategoryDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<MfaAccountDao> mfaAccountDaoProvider = Provider<MfaAccountDao>(
  (ref) => MfaAccountDao(ref.watch(appDatabaseProvider).db),
);

final Provider<AssetMfaRelationDao> assetMfaRelationDaoProvider =
    Provider<AssetMfaRelationDao>(
      (ref) => AssetMfaRelationDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<TotpService> totpServiceProvider = Provider<TotpService>(
  (ref) => TotpService(),
);

/// MFA 锁定服务：解锁会话仅存在内存，UI 状态不能作为明文密钥访问依据。
///
/// 用 `ref.read` 读取空闲时长：设置变化由页面显式调用 `updateIdleSeconds`，
/// 避免设置变更导致 Provider 重建、内存解锁会话被意外丢弃（或产生重复定时器）。
final Provider<MfaLockService> mfaLockServiceProvider =
    Provider<MfaLockService>((ref) {
      final settings = ref.read(appSettingsServiceProvider);
      final service = MfaLockService(
        authenticator: ref.watch(localAuthenticatorProvider),
        idleSeconds: settings.mfaIdleLockSeconds,
      );
      ref.onDispose(service.dispose);
      return service;
    });

final Provider<MfaSecretStore> mfaSecretStoreProvider =
    Provider<MfaSecretStore>(
      (ref) => MfaSecretStore(
        secureStorage: ref.watch(secureStorageServiceProvider),
        lockService: ref.watch(mfaLockServiceProvider),
      ),
    );

final Provider<MfaCategoryService> mfaCategoryServiceProvider =
    Provider<MfaCategoryService>(
      (ref) => MfaCategoryService(dao: ref.watch(mfaCategoryDaoProvider)),
    );

final Provider<MfaAccountService> mfaAccountServiceProvider =
    Provider<MfaAccountService>(
      (ref) => MfaAccountService(
        accountDao: ref.watch(mfaAccountDaoProvider),
        relationDao: ref.watch(assetMfaRelationDaoProvider),
        categoryService: ref.watch(mfaCategoryServiceProvider),
        secretStore: ref.watch(mfaSecretStoreProvider),
        lockService: ref.watch(mfaLockServiceProvider),
        totpService: ref.watch(totpServiceProvider),
      ),
    );

final Provider<MfaBackupService> mfaBackupServiceProvider =
    Provider<MfaBackupService>(
      (ref) => MfaBackupService(
        accountService: ref.watch(mfaAccountServiceProvider),
        secretStore: ref.watch(mfaSecretStoreProvider),
        lockService: ref.watch(mfaLockServiceProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        encryptionService: ref.watch(encryptionServiceProvider),
      ),
    );

// ---------------------------------------------------------------- 知识库

final Provider<KnowledgeCategoryDao> knowledgeCategoryDaoProvider =
    Provider<KnowledgeCategoryDao>(
      (ref) => KnowledgeCategoryDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeCategoryFavoriteDao>
knowledgeCategoryFavoriteDaoProvider = Provider<KnowledgeCategoryFavoriteDao>(
  (ref) => KnowledgeCategoryFavoriteDao(ref.watch(appDatabaseProvider).db),
);

final Provider<KnowledgeShortcutService> knowledgeShortcutServiceProvider =
    Provider<KnowledgeShortcutService>(
      (ref) => KnowledgeShortcutService(
        favoriteDao: ref.watch(knowledgeCategoryFavoriteDaoProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        settings: ref.watch(appSettingsServiceProvider),
      ),
    );

final Provider<KnowledgeDocumentDao> knowledgeDocumentDaoProvider =
    Provider<KnowledgeDocumentDao>(
      (ref) => KnowledgeDocumentDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeTagDao> knowledgeTagDaoProvider =
    Provider<KnowledgeTagDao>(
      (ref) => KnowledgeTagDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeVersionDao> knowledgeVersionDaoProvider =
    Provider<KnowledgeVersionDao>(
      (ref) => KnowledgeVersionDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeDraftDao> knowledgeDraftDaoProvider =
    Provider<KnowledgeDraftDao>(
      (ref) => KnowledgeDraftDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeFileDao> knowledgeFileDaoProvider =
    Provider<KnowledgeFileDao>(
      (ref) => KnowledgeFileDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeAttachmentDao> knowledgeAttachmentDaoProvider =
    Provider<KnowledgeAttachmentDao>(
      (ref) => KnowledgeAttachmentDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeRelationDao> knowledgeRelationDaoProvider =
    Provider<KnowledgeRelationDao>(
      (ref) => KnowledgeRelationDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<KnowledgeCategoryService> knowledgeCategoryServiceProvider =
    Provider<KnowledgeCategoryService>(
      (ref) => KnowledgeCategoryService(
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
      ),
    );

final Provider<KnowledgeDocumentService> knowledgeDocumentServiceProvider =
    Provider<KnowledgeDocumentService>(
      (ref) => KnowledgeDocumentService(
        database: ref.watch(appDatabaseProvider),
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        categoryService: ref.watch(knowledgeCategoryServiceProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        tagDao: ref.watch(knowledgeTagDaoProvider),
        versionDao: ref.watch(knowledgeVersionDaoProvider),
        draftDao: ref.watch(knowledgeDraftDaoProvider),
        attachmentDao: ref.watch(knowledgeAttachmentDaoProvider),
        versionRetention: () =>
            ref.read(appSettingsServiceProvider).knowledgeVersionRetention,
      ),
    );

final Provider<KnowledgeSearchService> knowledgeSearchServiceProvider =
    Provider<KnowledgeSearchService>(
      (ref) => KnowledgeSearchService(
        documentDao: ref.watch(knowledgeDocumentDaoProvider),
        categoryDao: ref.watch(knowledgeCategoryDaoProvider),
        relationDao: ref.watch(knowledgeRelationDaoProvider),
      ),
    );

final Provider<KnowledgeAttachmentService> knowledgeAttachmentServiceProvider =
    Provider<KnowledgeAttachmentService>(
      (ref) => KnowledgeAttachmentService(
        fileDao: ref.watch(knowledgeFileDaoProvider),
        attachmentDao: ref.watch(knowledgeAttachmentDaoProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        maxAttachmentBytes: () =>
            ref.read(appSettingsServiceProvider).knowledgeMaxAttachmentBytes,
      ),
    );

// ---------------------------------------------------------------- 工作台与工具

final Provider<ToolPreferenceService> toolPreferenceServiceProvider =
    Provider<ToolPreferenceService>(
      (ref) => ToolPreferenceService(
        ref.watch(appDatabaseProvider).db,
        usageEnabled: () =>
            ref.read(appSettingsServiceProvider).toolUsageStatsEnabled,
      ),
    );

/// 工作页「我的工具」：常用工具、添加/移除、排序与默认入口初始化。
final Provider<WorkspaceShortcutService> workspaceShortcutServiceProvider =
    Provider<WorkspaceShortcutService>(
      (ref) => WorkspaceShortcutService(
        preferences: ref.watch(toolPreferenceServiceProvider),
        settings: ref.watch(appSettingsServiceProvider),
      ),
    );

final Provider<PasswordGenerator> passwordGeneratorProvider =
    Provider<PasswordGenerator>((ref) => PasswordGenerator());

final Provider<DnsResolver> dnsResolverProvider = Provider<DnsResolver>(
  (ref) => DnsResolver(),
);

final Provider<NetworkProbeService> networkProbeServiceProvider =
    Provider<NetworkProbeService>((ref) => NetworkProbeService());

final Provider<SslCheckerService> sslCheckerServiceProvider =
    Provider<SslCheckerService>((ref) => SslCheckerService());

final Provider<SslRecordDao> sslRecordDaoProvider = Provider<SslRecordDao>(
  (ref) => SslRecordDao(ref.watch(appDatabaseProvider).db),
);

final Provider<SslAssetService> sslAssetServiceProvider =
    Provider<SslAssetService>(
      (ref) => SslAssetService(
        assetRepository: ref.watch(assetRepositoryProvider),
        recordDao: ref.watch(sslRecordDaoProvider),
        taskLinkService: ref.watch(assetTaskLinkServiceProvider),
      ),
    );

// ---------------------------------------------------------------- 备份

final Provider<BackupRecordDao> backupRecordDaoProvider =
    Provider<BackupRecordDao>(
      (ref) => BackupRecordDao(ref.watch(appDatabaseProvider).db),
    );

final Provider<BusinessBackupService> businessBackupServiceProvider =
    Provider<BusinessBackupService>(
      (ref) => BusinessBackupService(
        database: ref.watch(appDatabaseProvider).db,
        fileStorage: ref.watch(fileStorageServiceProvider),
        encryptionService: ref.watch(encryptionServiceProvider),
        recordDao: ref.watch(backupRecordDaoProvider),
        afterRestore: () async {
          // 恢复后重新补齐周期记录并校准系统通知（幂等）。
          await ref.read(taskServiceProvider).recoverOnStartup();
          ref
              .read(taskChangeNotifierProvider)
              .notify(TaskChangeType.taskUpdated);
        },
      ),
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

/// 通知对账服务：启动、回前台、任务变更与手动刷新时校准系统通知。
final Provider<NotificationReconcileService>
notificationReconcileServiceProvider = Provider<NotificationReconcileService>(
  (ref) => NotificationReconcileService(
    instanceDao: ref.watch(taskInstanceDaoProvider),
    scheduler: ref.watch(reminderSchedulerProvider),
    notificationService: ref.watch(notificationServiceProvider),
    storageService: ref.watch(storageServiceProvider),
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
        knowledgeDocumentService: ref.watch(knowledgeDocumentServiceProvider),
        knowledgeRelationDao: ref.watch(knowledgeRelationDaoProvider),
      ),
    );

final Provider<AiTaskOperationService> aiTaskOperationServiceProvider =
    Provider<AiTaskOperationService>(
      (ref) => AiTaskOperationService(
        dao: ref.watch(aiTaskOperationDaoProvider),
        executor: ref.watch(aiOperationExecutorProvider),
      ),
    );

/// AI 知识库查询：只在允许 AI 读取的文档范围内检索。
final Provider<AiKnowledgeQueryService> aiKnowledgeQueryServiceProvider =
    Provider<AiKnowledgeQueryService>(
      (ref) => AiKnowledgeQueryService(
        categoryService: ref.watch(knowledgeCategoryServiceProvider),
        searchService: ref.watch(knowledgeSearchServiceProvider),
        relationDao: ref.watch(knowledgeRelationDaoProvider),
      ),
    );

/// AI 知识库写入校验：prepare_* 只生成计划，不直接写库。
final Provider<AiKnowledgeValidator> aiKnowledgeValidatorProvider =
    Provider<AiKnowledgeValidator>(
      (ref) => AiKnowledgeValidator(
        categoryService: ref.watch(knowledgeCategoryServiceProvider),
        documentService: ref.watch(knowledgeDocumentServiceProvider),
        taskRepository: ref.watch(taskRepositoryProvider),
      ),
    );

final Provider<AiToolRegistry> aiToolRegistryProvider =
    Provider<AiToolRegistry>(
      (ref) => AiToolRegistry(
        queryService: ref.watch(localTaskQueryServiceProvider),
        validator: ref.watch(aiOperationValidatorProvider),
        operationService: ref.watch(aiTaskOperationServiceProvider),
        knowledgeQueryService: ref.watch(aiKnowledgeQueryServiceProvider),
        knowledgeValidator: ref.watch(aiKnowledgeValidatorProvider),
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

/// OCR 数据优化器：把完整 OCR 数据清洗为紧凑 TSV，去除坐标与重复字段。
final Provider<OcrDataOptimizer> ocrDataOptimizerProvider =
    Provider<OcrDataOptimizer>((ref) => const OcrDataOptimizer());

/// 本地规则解析器：高置信度字段直接生成草稿，不确定的行送 AI。
final Provider<AssetLocalParser> assetLocalParserProvider =
    Provider<AssetLocalParser>((ref) => AssetLocalParser());

/// 资产识别诊断收集器：Debug 环境记录各阶段字符数/Token/批次/错误。
final Provider<AssetAiDiagnostics> assetAiDiagnosticsProvider =
    Provider<AssetAiDiagnostics>((ref) => AssetAiDiagnostics());

/// Token 预算服务：从用户 AI 配置中读取预算参数（向后兼容，未配置时用默认）。
final Provider<AiTokenBudgetService> aiTokenBudgetServiceProvider =
    Provider<AiTokenBudgetService>((ref) {
      final config = ref.watch(aiConfigRepositoryProvider).load();
      return AiTokenBudgetService(config: config.effectiveBudget);
    });

/// 资产识别专用 AI 客户端：与聊天历史/任务工具完全解耦，
/// 仅复用 API Key / BaseURL / Model / Dio / 超时与异常处理。
final Provider<AssetAiClient> assetAiClientProvider = Provider<AssetAiClient>(
  (ref) => OpenAiAssetClient(
    configRepository: ref.watch(aiConfigRepositoryProvider),
    client: ref.watch(openAiClientProvider),
    budgetService: ref.watch(aiTokenBudgetServiceProvider),
  ),
);

/// 本地结果合并器：所有批次结果在本地合并，禁止再次发 AI 汇总。
final Provider<AssetResultMerger> assetResultMergerProvider =
    Provider<AssetResultMerger>((ref) => const AssetResultMerger());

/// 动态分批处理器：按预算分批，支持上下文超限自动拆分、限流退避、取消。
final Provider<AssetAiBatchProcessor> assetAiBatchProcessorProvider =
    Provider<AssetAiBatchProcessor>(
      (ref) => AssetAiBatchProcessor(
        client: ref.watch(assetAiClientProvider),
        budgetService: ref.watch(aiTokenBudgetServiceProvider),
        diagnostics: ref.watch(assetAiDiagnosticsProvider),
      ),
    );

/// 资产 AI 解析协调器：串联优化 → 本地解析 → 分批 → 合并。
final Provider<AssetAiParser> assetAiParserProvider = Provider<AssetAiParser>(
  (ref) => AssetAiParser(
    aiClient: ref.watch(assetAiClientProvider),
    evidenceValidator: ref.watch(assetEvidenceValidatorProvider),
    fieldExtractor: ref.watch(assetFieldExtractorProvider),
    optimizer: ref.watch(ocrDataOptimizerProvider),
    localParser: ref.watch(assetLocalParserProvider),
    budgetService: ref.watch(aiTokenBudgetServiceProvider),
    batchProcessor: ref.watch(assetAiBatchProcessorProvider),
    merger: ref.watch(assetResultMergerProvider),
    diagnostics: ref.watch(assetAiDiagnosticsProvider),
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
