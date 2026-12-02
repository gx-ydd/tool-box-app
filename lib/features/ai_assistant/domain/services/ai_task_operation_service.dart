import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/ai_task_operation_dao.dart';
import '../../data/models/ai_task_operation.dart';
import 'ai_operation_executor.dart';

/// AI 任务操作计划管理。
///
/// 生命周期：pending_confirmation → executing → success / failed，
/// 或 cancelled / expired。历史卡片不能重复执行。
class AiTaskOperationService {
  AiTaskOperationService({
    required AiTaskOperationDao dao,
    required AiOperationExecutor executor,
    Duration? ttl,
  }) : _dao = dao,
       _executor = executor,
       _ttl =
           ttl ?? const Duration(minutes: AppConstants.aiOperationTtlMinutes);

  final AiTaskOperationDao _dao;
  final AiOperationExecutor _executor;
  final Duration _ttl;

  /// 保存一个待确认的操作计划。
  Future<AiTaskOperation> createPlan({
    required AiOperationType type,
    required Map<String, dynamic> payload,
    required String sessionId,
    required String messageId,
  }) async {
    final now = DateTime.now();
    final operation = AiTaskOperation(
      id: IdUtils.next(),
      sessionId: sessionId,
      messageId: messageId,
      type: type,
      requestPayload: payload,
      status: AiOperationStatus.pendingConfirmation,
      targetTaskId: payload['task_id'] as String?,
      targetTaskInstanceId: payload['instance_id'] as String?,
      createdAt: now,
      expiresAt: now.add(_ttl),
    );
    await _dao.insert(operation);
    return operation;
  }

  /// 读取会话内的全部操作（自动把过期计划标记为 expired）。
  Future<List<AiTaskOperation>> listForSession(String sessionId) async {
    await _dao.expirePending();
    return _dao.listBySession(sessionId);
  }

  Future<List<AiTaskOperation>> listForMessage(String messageId) async {
    await _dao.expirePending();
    return _dao.listByMessage(messageId);
  }

  /// 取消计划：只允许在待确认状态取消。
  Future<AiTaskOperation> cancel(AiTaskOperation operation) async {
    if (operation.status != AiOperationStatus.pendingConfirmation) {
      throw const AppException(AppErrorType.validation, '该操作已处理，无法取消');
    }
    final updated = operation.copyWith(status: AiOperationStatus.cancelled);
    await _dao.update(updated);
    return updated;
  }

  /// 执行计划。重复执行、过期、已取消均会被拒绝。
  Future<AiTaskOperation> execute(AiTaskOperation operation) async {
    final latest = await _dao.findById(operation.id);
    if (latest == null) {
      throw const AppException(AppErrorType.validation, '操作计划不存在');
    }
    final now = DateTime.now();
    if (latest.status == AiOperationStatus.success) {
      throw const AppException(AppErrorType.validation, '该操作已执行成功，无需重复执行');
    }
    if (latest.status == AiOperationStatus.cancelled) {
      throw const AppException(AppErrorType.validation, '该操作已取消，无法执行');
    }
    if (latest.status == AiOperationStatus.executing) {
      throw const AppException(AppErrorType.validation, '该操作正在执行中');
    }
    if (!latest.canExecuteAt(now)) {
      final expired = latest.copyWith(status: AiOperationStatus.expired);
      await _dao.update(expired);
      throw const AppException(AppErrorType.validation, '操作计划已过期，请重新让 AI 生成');
    }

    final executing = latest.copyWith(
      status: AiOperationStatus.executing,
      confirmedAt: now,
    );
    await _dao.update(executing);

    try {
      final result = await _executor.execute(executing);
      final succeeded = executing.copyWith(
        status: AiOperationStatus.success,
        resultPayload: result,
        executedAt: DateTime.now(),
        targetTaskId: () =>
            result['new_task_id'] as String? ??
            result['task_id'] as String? ??
            executing.targetTaskId,
      );
      await _dao.update(succeeded);
      return succeeded;
    } on AppException catch (error) {
      final failed = executing.copyWith(
        status: AiOperationStatus.failed,
        errorMessage: error.message,
        executedAt: DateTime.now(),
      );
      await _dao.update(failed);
      rethrow;
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('AI 操作执行失败', error: error, stackTrace: stackTrace);
      final failed = executing.copyWith(
        status: AiOperationStatus.failed,
        errorMessage: '操作执行失败，请稍后重试',
        executedAt: DateTime.now(),
      );
      await _dao.update(failed);
      throw const AppException(AppErrorType.unknown, '操作执行失败，请稍后重试');
    }
  }
}
