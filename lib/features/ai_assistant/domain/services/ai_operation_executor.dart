import '../../../../core/database/app_database.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/timezone_service.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../../knowledge_base/data/dao/knowledge_relation_dao.dart';
import '../../../knowledge_base/domain/services/knowledge_document_service.dart';
import '../../../tasks/data/dao/task_action_log_dao.dart';
import '../../../tasks/data/dao/task_dao.dart';
import '../../../tasks/data/dao/task_instance_dao.dart';
import '../../../tasks/data/repositories/task_repository.dart';
import '../../../tasks/domain/services/reminder_scheduler.dart';
import '../../../tasks/domain/services/task_category_service.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/domain/services/task_generation_service.dart';
import '../../../tasks/domain/services/task_notification_coordinator.dart';
import '../../../tasks/domain/services/task_service.dart';
import '../../data/models/ai_task_operation.dart';
import '../operations/knowledge_operation_handler.dart';
import '../operations/task_operation_handler.dart';

/// 执行用户确认后的 AI 操作计划。
///
/// V3.3.2 起本类只做两件事：**分发** 与 **统一错误出口**。
/// 具体业务在 [TaskOperationHandler] / [KnowledgeOperationHandler] 中实现，
/// 二者都不允许绕开现有业务服务（`TaskService` / `KnowledgeDocumentService`）。
///
/// 保持不变的行为：
/// - 计划必须在有效期内且已通过用户确认（由 `AiTaskOperationService` 保证）；
/// - 执行前校验 `target_updated_at` / `target_task_updated_at` 版本快照；
/// - 批量写入保持单事务；
/// - 通知在事务成功后注册，失败只记录状态不伪造成功。
class AiOperationExecutor {
  AiOperationExecutor({
    required AppDatabase database,
    required TaskService taskService,
    required TaskGenerationService generationService,
    required TaskRepository repository,
    required TaskCategoryService categoryService,
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
    required ReminderScheduler reminderScheduler,
    required TaskChangeNotifier changeNotifier,
    required TimezoneService timezoneService,
    required KnowledgeDocumentService knowledgeDocumentService,
    required KnowledgeRelationDao knowledgeRelationDao,
  }) {
    final notifications = TaskNotificationCoordinator(
      scheduler: reminderScheduler,
    );
    _tasks = TaskOperationHandler(
      database: database,
      taskService: taskService,
      generationService: generationService,
      repository: repository,
      categoryService: categoryService,
      taskDao: taskDao,
      instanceDao: instanceDao,
      logDao: logDao,
      notifications: notifications,
      changeNotifier: changeNotifier,
      timezoneService: timezoneService,
    );
    _knowledge = KnowledgeOperationHandler(
      documentService: knowledgeDocumentService,
      relationDao: knowledgeRelationDao,
      taskService: taskService,
      changeNotifier: changeNotifier,
    );
  }

  late final TaskOperationHandler _tasks;
  late final KnowledgeOperationHandler _knowledge;

  /// 执行计划，返回结果摘要；失败抛出 [AppException] 由调用方记录。
  Future<Map<String, dynamic>> execute(AiTaskOperation operation) async {
    try {
      return switch (operation.type) {
        AiOperationType.createTask ||
        AiOperationType.updateTask ||
        AiOperationType.deleteTask ||
        AiOperationType.completeTask ||
        AiOperationType.snoozeTask ||
        AiOperationType.createNextTask ||
        AiOperationType.completeAndCreateNext ||
        AiOperationType.batchCreateTasks ||
        AiOperationType.batchDeleteTasks => _tasks.execute(operation),
        AiOperationType.createKnowledge ||
        AiOperationType.updateKnowledge ||
        AiOperationType.deleteKnowledge ||
        AiOperationType.createTaskFromKnowledge ||
        AiOperationType.linkKnowledgeToAsset ||
        AiOperationType.linkKnowledgeToTask => _knowledge.execute(operation),
      };
    } on AppException {
      rethrow;
    } on Object catch (error, stackTrace) {
      // 未预期异常统一转换为业务错误，避免把底层堆栈透给对话卡片。
      LoggerUtils.e('AI 操作执行失败', error: error, stackTrace: stackTrace);
      throw const AppException(AppErrorType.unknown, '操作执行失败，请稍后重试');
    }
  }
}
