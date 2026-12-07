import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../knowledge_base/data/dao/knowledge_relation_dao.dart';
import '../../../knowledge_base/data/models/knowledge_document.dart';
import '../../../knowledge_base/domain/services/knowledge_document_service.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/domain/services/task_service.dart';
import '../../../tasks/data/models/repeat_type.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../data/models/ai_task_operation.dart';
import 'ai_operation_payload.dart';

/// 知识库类 AI 操作的执行器。
///
/// 边界：
/// - 文档写入只经 [KnowledgeDocumentService]（revision、历史版本、标签、索引
///   都在其内部统一处理），不直接操作 DAO；
/// - 删除是软删除，历史版本保留；
/// - 不绕过用户确认：本类只会被已确认的操作计划调用。
class KnowledgeOperationHandler {
  KnowledgeOperationHandler({
    required KnowledgeDocumentService documentService,
    required KnowledgeRelationDao relationDao,
    required TaskService taskService,
    required TaskChangeNotifier changeNotifier,
  }) : _documentService = documentService,
       _relationDao = relationDao,
       _taskService = taskService,
       _changeNotifier = changeNotifier;

  final KnowledgeDocumentService _documentService;
  final KnowledgeRelationDao _relationDao;
  final TaskService _taskService;
  final TaskChangeNotifier _changeNotifier;

  Future<Map<String, dynamic>> execute(AiTaskOperation operation) async {
    switch (operation.type) {
      case AiOperationType.createKnowledge:
        return _create(operation.requestPayload);
      case AiOperationType.updateKnowledge:
        return _update(operation.requestPayload);
      case AiOperationType.deleteKnowledge:
        return _delete(operation.requestPayload);
      case AiOperationType.createTaskFromKnowledge:
        return _createTask(operation.requestPayload);
      case AiOperationType.linkKnowledgeToAsset:
        return _linkAsset(operation.requestPayload);
      case AiOperationType.linkKnowledgeToTask:
        return _linkTask(operation.requestPayload);
      default:
        throw AppException(
          AppErrorType.validation,
          '不支持的知识操作类型：${operation.type.wire}',
        );
    }
  }

  Future<Map<String, dynamic>> _create(Map<String, dynamic> payload) async {
    final preview =
        (payload['preview'] as Map?)?.cast<String, dynamic>() ?? payload;
    final document = await _documentService.create(
      KnowledgeDocumentInput(
        title: (preview['title'] as String?) ?? '',
        categoryId:
            (preview['category_id'] as String?) ??
            (payload['category_id'] as String?) ??
            'other',
        summary: preview['summary'] as String?,
        content: (preview['content'] as String?) ?? '',
        documentType: KnowledgeDocumentType.fromWire(
          preview['document_type'] as String? ??
              payload['document_type'] as String?,
        ),
        codeLanguage: preview['code_language'] as String?,
        tagNames: _tagsOf(preview),
        aiAccessEnabled: preview['ai_access_enabled'] == true,
        sourceType: KnowledgeSourceType.aiGenerated,
      ),
    );
    return <String, dynamic>{
      'document_id': document.id,
      'title': document.title,
      'revision': document.revision,
      'message': '知识文档已创建',
    };
  }

  Future<Map<String, dynamic>> _update(Map<String, dynamic> payload) async {
    final document = await _requireDocument(payload);
    final baseRevision = AiOperationPayload.intOf(payload['base_revision']);
    if (baseRevision != null && baseRevision != document.revision) {
      throw const AppException(AppErrorType.validation, '文档已被修改，请重新读取后再确认修改');
    }
    final preview =
        (payload['preview'] as Map?)?.cast<String, dynamic>() ?? payload;
    final updated = await _documentService.update(
      document: document,
      baseRevision: document.revision,
      input: KnowledgeDocumentInput(
        title: (preview['title'] as String?) ?? document.title,
        categoryId: (preview['category_id'] as String?) ?? document.categoryId,
        summary: preview['summary'] as String?,
        content: (preview['content'] as String?) ?? document.content,
        documentType: document.documentType,
        codeLanguage: document.codeLanguage,
        metadata: document.metadata,
        tagNames: _tagsOf(preview),
        isFavorite: document.isFavorite,
        isPinned: document.isPinned,
        aiAccessEnabled: document.aiAccessEnabled,
        sourceType: KnowledgeSourceType.aiGenerated,
        changeSummary: 'AI 修改',
      ),
    );
    return <String, dynamic>{
      'document_id': updated.id,
      'title': updated.title,
      'revision': updated.revision,
      'message': '知识文档已更新，并生成新的历史版本',
    };
  }

  Future<Map<String, dynamic>> _delete(Map<String, dynamic> payload) async {
    final document = await _requireDocument(payload);
    await _documentService.delete(document.id);
    return <String, dynamic>{
      'document_id': document.id,
      'title': document.title,
      'message': '知识文档已删除（软删除，历史版本保留）',
    };
  }

  Future<Map<String, dynamic>> _createTask(Map<String, dynamic> payload) async {
    final document = await _requireDocument(payload, label: '来源文档');
    final definition = await _taskService.createTask(
      title: (payload['title'] as String?) ?? '执行：${document.title}',
      description: payload['description'] as String?,
      reminderAt: AiOperationPayload.parseTime(payload['reminder_at']),
      repeatType: RepeatType.none,
      categoryId: (payload['category_id'] as String?) ?? TaskCategory.otherId,
    );
    await _relationDao.upsertTask(
      documentId: document.id,
      taskId: definition.id,
      relationType: 'runbook',
    );
    _changeNotifier.notify(TaskChangeType.taskCreated);
    return <String, dynamic>{
      'task_id': definition.id,
      'title': definition.title,
      'document_id': document.id,
      'reminder_text': DateTimeUtils.formatDateTime(
        definition.initialReminderAt,
      ),
      'message': '已从知识文档创建运维任务',
    };
  }

  Future<Map<String, dynamic>> _linkAsset(Map<String, dynamic> payload) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final assetId = (payload['asset_id'] as String?) ?? '';
    await _relationDao.upsertAsset(
      documentId: documentId,
      assetId: assetId,
      relationType: (payload['relation_type'] as String?) ?? 'reference',
      description: payload['description'] as String?,
    );
    return <String, dynamic>{
      'document_id': documentId,
      'asset_id': assetId,
      'message': '已建立知识与资产关联',
    };
  }

  Future<Map<String, dynamic>> _linkTask(Map<String, dynamic> payload) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final taskId = (payload['task_id'] as String?) ?? '';
    await _relationDao.upsertTask(
      documentId: documentId,
      taskId: taskId,
      relationType: (payload['relation_type'] as String?) ?? 'reference',
      description: payload['description'] as String?,
    );
    return <String, dynamic>{
      'document_id': documentId,
      'task_id': taskId,
      'message': '已建立知识与任务关联',
    };
  }

  Future<KnowledgeDocument> _requireDocument(
    Map<String, dynamic> payload, {
    String label = '目标文档',
  }) async {
    final documentId = (payload['document_id'] as String?) ?? '';
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw AppException(AppErrorType.validation, '$label不存在或已删除');
    }
    return document;
  }

  List<String> _tagsOf(Map<String, dynamic> preview) =>
      (preview['tags'] as List?)
          ?.map((item) => '$item')
          .toList(growable: false) ??
      const <String>[];
}
