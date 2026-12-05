import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../knowledge_base/data/models/knowledge_category.dart';
import '../../../knowledge_base/data/models/knowledge_document.dart';
import '../../../knowledge_base/data/models/knowledge_tag.dart';
import '../../../knowledge_base/domain/services/knowledge_category_service.dart';
import '../../../knowledge_base/domain/services/knowledge_document_service.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/data/repositories/task_repository.dart';

/// AI 知识库写入参数校验。
///
/// 与任务操作一致：`prepare_*` 只生成结构化计划，不直接写库；
/// 校验阶段就把分类、文档、任务的存在性与权限确认好，
/// 用户确认后由本地业务服务执行。
class AiKnowledgeValidator {
  AiKnowledgeValidator({
    required KnowledgeCategoryService categoryService,
    required KnowledgeDocumentService documentService,
    required TaskRepository taskRepository,
  }) : _categoryService = categoryService,
       _documentService = documentService,
       _taskRepository = taskRepository;

  final KnowledgeCategoryService _categoryService;
  final KnowledgeDocumentService _documentService;
  final TaskRepository _taskRepository;

  Future<Map<String, dynamic>> createKnowledge(
    Map<String, dynamic> args,
  ) async {
    final title = _requireString(args, 'title');
    if (title.length > AppConstants.maxKnowledgeTitleLength) {
      throw const AppException(AppErrorType.validation, '文档标题过长');
    }
    final categoryId = (args['category_id'] as String?)?.trim() ?? '';
    final category = categoryId.isEmpty
        ? await _fallbackCategory()
        : await _categoryService.requireEnabled(categoryId);
    final documentType = KnowledgeDocumentType.fromWire(
      args['document_type'] as String?,
    );
    final content = (args['content'] as String?) ?? '';
    if (content.length > AppConstants.maxKnowledgeContentLength) {
      throw const AppException(AppErrorType.validation, '正文超过长度上限');
    }
    final tags = _parseTags(args['tags']);
    return <String, dynamic>{
      'title': title,
      'category_id': category.id,
      'category_name': category.name,
      'document_type': documentType.wire,
      'document_type_label': documentType.label,
      'summary': _optionalString(args, 'summary'),
      'content_preview': content.length > 200
          ? '${content.substring(0, 200)}…'
          : content,
      'content_length': content.length,
      'tags': tags,
      'ai_access_enabled': args['ai_access_enabled'] == true,
      'code_language': _optionalString(args, 'code_language'),
      'preview': <String, dynamic>{
        'title': title,
        'category': category.name,
        'type': documentType.label,
        'tags': tags,
        'content': content,
        'summary': _optionalString(args, 'summary'),
        'code_language': _optionalString(args, 'code_language'),
        'ai_access_enabled': args['ai_access_enabled'] == true,
      },
    };
  }

  Future<Map<String, dynamic>> updateKnowledge(
    Map<String, dynamic> args,
  ) async {
    final documentId = _requireString(args, 'document_id');
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    final title = (args['title'] as String?)?.trim();
    final content = args['content'] as String?;
    final summary = args['summary'] as String?;
    final categoryId = (args['category_id'] as String?)?.trim();
    if (title == null &&
        content == null &&
        summary == null &&
        categoryId == null) {
      throw const AppException(AppErrorType.validation, '没有需要修改的字段');
    }
    KnowledgeCategory? category;
    if (categoryId != null && categoryId.isNotEmpty) {
      category = await _categoryService.requireEnabled(categoryId);
    }
    return <String, dynamic>{
      'document_id': document.id,
      'base_revision': document.revision,
      'current_title': document.title,
      'title': title ?? document.title,
      'summary': summary ?? document.summary,
      'category_id': category?.id ?? document.categoryId,
      'category_name': category?.name,
      'document_type': document.documentType.wire,
      'content_preview': (content ?? document.content).length > 200
          ? '${(content ?? document.content).substring(0, 200)}…'
          : (content ?? document.content),
      'preview': <String, dynamic>{
        'title': title ?? document.title,
        'summary': summary ?? document.summary,
        'category_id': category?.id ?? document.categoryId,
        'content': content ?? document.content,
        'tags': <String>[],
      },
      'note': '修改将生成新的历史版本，原版本保留。',
    };
  }

  Future<Map<String, dynamic>> deleteKnowledge(
    Map<String, dynamic> args,
  ) async {
    final documentId = _requireString(args, 'document_id');
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    return <String, dynamic>{
      'document_id': document.id,
      'title': document.title,
      'revision': document.revision,
      'note': '删除为软删除，历史版本仍保留在当前设备数据库中。',
    };
  }

  Future<Map<String, dynamic>> createTaskFromKnowledge(
    Map<String, dynamic> args,
  ) async {
    final documentId = _requireString(args, 'document_id');
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    final title = (args['title'] as String?)?.trim().isNotEmpty == true
        ? (args['title'] as String).trim()
        : '执行：${document.title}';
    final reminderAt =
        _parseDateTime(args['reminder_at']) ??
        DateTime.now().add(const Duration(days: 1));
    if (!reminderAt.isAfter(DateTime.now())) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }
    return <String, dynamic>{
      'document_id': document.id,
      'document_title': document.title,
      'title': title,
      'description':
          _optionalString(args, 'description') ??
          '依据知识文档《${document.title}》（v${document.revision}）执行',
      'reminder_at': reminderAt.toIso8601String(),
      'reminder_text': _format(reminderAt),
      'category_id': TaskCategory.otherId,
      'note': '任务创建后会与来源知识文档建立关联。',
    };
  }

  Future<Map<String, dynamic>> linkToAsset(Map<String, dynamic> args) async {
    final documentId = _requireString(args, 'document_id');
    final assetId = _requireString(args, 'asset_id');
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    if (!RegExp(r'^[0-9a-fA-F\-]{8,}$').hasMatch(assetId)) {
      throw const AppException(AppErrorType.validation, '资产 ID 格式不正确');
    }
    return <String, dynamic>{
      'document_id': document.id,
      'document_title': document.title,
      'asset_id': assetId,
      'relation_type': (args['relation_type'] as String?) ?? 'reference',
      'description': _optionalString(args, 'description'),
    };
  }

  Future<Map<String, dynamic>> linkToTask(Map<String, dynamic> args) async {
    final documentId = _requireString(args, 'document_id');
    final taskId = _requireString(args, 'task_id');
    final document = await _documentService.findById(documentId);
    if (document == null) {
      throw const AppException(AppErrorType.validation, '目标文档不存在或已删除');
    }
    final task = await _taskRepository.findDefinition(taskId);
    if (task == null || task.isDeleted) {
      throw const AppException(AppErrorType.validation, '目标任务不存在或已删除');
    }
    return <String, dynamic>{
      'document_id': document.id,
      'document_title': document.title,
      'task_id': task.id,
      'task_title': task.title,
      'relation_type': (args['relation_type'] as String?) ?? 'reference',
      'description': _optionalString(args, 'description'),
    };
  }

  Future<KnowledgeCategory> _fallbackCategory() async {
    final other = await _categoryService.findById(KnowledgeCategory.otherId);
    if (other == null) {
      throw const AppException(AppErrorType.validation, '缺少兜底分类，请先在知识库中创建分类');
    }
    return other;
  }

  List<String> _parseTags(Object? raw) {
    if (raw is List) {
      return raw
          .map((item) => '$item'.trim())
          .where((item) => item.isNotEmpty)
          .toSet()
          .take(AppConstants.maxKnowledgeTags)
          .toList(growable: false);
    }
    if (raw is String) {
      return raw
          .split(RegExp(r'[，,]'))
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toSet()
          .take(AppConstants.maxKnowledgeTags)
          .toList(growable: false);
    }
    return const <String>[];
  }

  String _requireString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw AppException(AppErrorType.validation, '缺少参数 $key');
  }

  String? _optionalString(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    return null;
  }

  DateTime? _parseDateTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  String _format(DateTime value) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} '
        '${two(value.hour)}:${two(value.minute)}';
  }

  /// 标签规范化（供测试断言）。
  static String normalizeTag(String name) => KnowledgeTag.normalize(name);
}
