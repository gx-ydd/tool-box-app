import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/ai_assistant/data/repositories/ai_config_repository.dart';
import '../../features/ai_assistant/domain/ai_chat_engine.dart';
import '../../features/ai_assistant/domain/ai_tool_registry.dart';
import '../../features/ai_assistant/domain/chat_context_builder.dart';
import '../../features/ai_assistant/domain/knowledge/ai_knowledge_query_service.dart';
import '../../features/ai_assistant/domain/knowledge/ai_knowledge_validator.dart';
import '../../features/ai_assistant/domain/local_task_query_service.dart';
import '../../features/ai_assistant/domain/openai_client.dart';
import '../../features/ai_assistant/domain/services/ai_operation_executor.dart';
import '../../features/ai_assistant/domain/services/ai_operation_validator.dart';
import '../../features/ai_assistant/domain/services/ai_task_operation_service.dart';
import '../../features/ai_assistant/domain/token_budget/ai_token_budget_service.dart';
import '../providers/knowledge_providers.dart';
import 'core_providers.dart';
import 'database_providers.dart';
import 'notification_providers.dart';
import 'task_providers.dart';

/// AI 模块装配。
///
/// 唯一出站口是 [openAiClientProvider]（内部强制经过 `AiOutboundGuard`）；
/// 不得新增绕过该客户端的 Dio 实例。写入类操作只生成计划，
/// 由用户确认后交给 [aiOperationExecutorProvider] 执行。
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

/// Token 预算服务：从用户 AI 配置中读取预算参数（向后兼容，未配置时用默认）。
final Provider<AiTokenBudgetService> aiTokenBudgetServiceProvider =
    Provider<AiTokenBudgetService>((ref) {
      final config = ref.watch(aiConfigRepositoryProvider).load();
      return AiTokenBudgetService(config: config.effectiveBudget);
    });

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

/// AI 请求上下文组装（System Prompt / 分类摘要 / 历史范围）。
///
/// 放在 Provider 里是为了让页面与 Notifier 用同一份策略，
/// 避免各入口对「保留多少轮历史」有不同实现。
final Provider<ChatContextBuilder> chatContextBuilderProvider =
    Provider<ChatContextBuilder>(
      (ref) => ChatContextBuilder(
        queryService: ref.watch(localTaskQueryServiceProvider),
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
