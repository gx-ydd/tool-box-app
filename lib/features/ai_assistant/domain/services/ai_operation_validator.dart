import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../tasks/data/models/repeat_type.dart';
import '../../../tasks/data/models/snooze_option.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../../tasks/data/models/task_instance.dart';
import '../../../tasks/data/repositories/task_repository.dart';
import '../../../tasks/domain/services/reminder_strategy_service.dart';
import '../../../tasks/domain/services/task_category_service.dart';

/// AI 操作参数校验与归一化。
///
/// 所有 `prepare_*` 工具的参数都要经过这里：
/// - 本地类型校验（字符串/数字/时间格式）；
/// - 业务校验（分类存在且启用、任务存在、重复规则合法）；
/// - 生成可直接展示与执行的结构化计划。
class AiOperationValidator {
  AiOperationValidator({
    required TaskRepository repository,
    required TaskCategoryService categoryService,
    required ReminderStrategyService reminderStrategy,
  }) : _repository = repository,
       _categoryService = categoryService,
       _reminderStrategy = reminderStrategy;

  final TaskRepository _repository;
  final TaskCategoryService _categoryService;
  final ReminderStrategyService _reminderStrategy;

  // ------------------------------------------------------------ 单任务操作

  Future<Map<String, dynamic>> createTask(Map<String, dynamic> args) async {
    final title = _requireString(args, 'title');
    if (title.length > AppConstants.maxTitleLength) {
      throw const AppException(AppErrorType.validation, '任务标题过长');
    }
    final description = _optionalString(args, 'description');
    final category = await _resolveCategory(
      args['category_id'] as String?,
      args['category_name'] as String?,
    );
    final explicit = _parseDateTime(args['reminder_at'] as String?);
    final reminder = explicit ?? _reminderStrategy.defaultReminderAt(category);
    if (reminder == null) {
      throw AppException(
        AppErrorType.validation,
        '分类「${category.name}」没有默认提醒策略，请向用户确认提醒时间',
      );
    }
    if (!reminder.isAfter(DateTime.now())) {
      throw const AppException(AppErrorType.validation, '提醒时间必须晚于当前时间');
    }

    final repeatType = _parseRepeatType(args['repeat_type'] as String?);
    final repeatRule = _parseRepeatRule(repeatType, args['repeat_rule']);

    return <String, dynamic>{
      'title': title,
      'description': description,
      'category_id': category.id,
      'category_name': category.name,
      'reminder_at': DateTimeUtils.formatIsoLocal(reminder),
      'reminder_text': DateTimeUtils.formatDateTime(reminder),
      'reminder_source': explicit == null ? 'category_default' : 'user',
      'strategy_label': category.strategyLabel,
      'repeat_type': repeatType.wire,
      'repeat_rule': repeatRule?.toJson(),
      'expires_at': _parseDateTime(args['expires_at'] as String?) == null
          ? null
          : DateTimeUtils.formatIsoLocal(
              _parseDateTime(args['expires_at'] as String?)!,
            ),
      'advance_reminder_days': _optionalInt(args['advance_reminder_days']),
    };
  }

  Future<Map<String, dynamic>> updateTask(Map<String, dynamic> args) async {
    final instance = await _requireInstance(args);
    final definition = await _requireDefinition(instance.taskId);
    final scope = (args['scope'] as String?)?.trim() == 'series'
        ? 'series'
        : 'instance';

    final changes = <String, dynamic>{};
    final before = <String, dynamic>{};

    final title = _optionalString(args, 'title');
    if (title != null) {
      changes['title'] = title;
      before['title'] = definition.title;
    }
    if (args.containsKey('description')) {
      final description = _optionalString(args, 'description');
      changes['description'] = description;
      before['description'] = definition.description;
    }
    if (args['category_id'] != null || args['category_name'] != null) {
      final category = await _resolveCategory(
        args['category_id'] as String?,
        args['category_name'] as String?,
      );
      changes['category_id'] = category.id;
      changes['category_name'] = category.name;
      before['category_name'] = instance.categoryLabel;
    }
    final reminder = _parseDateTime(args['reminder_at'] as String?);
    if (reminder != null) {
      if (!reminder.isAfter(DateTime.now())) {
        throw const AppException(AppErrorType.validation, '新的提醒时间必须晚于当前时间');
      }
      changes['reminder_at'] = DateTimeUtils.formatIsoLocal(reminder);
      changes['reminder_text'] = DateTimeUtils.formatDateTime(reminder);
      before['reminder_text'] = DateTimeUtils.formatDateTime(
        instance.reminderAt,
      );
    }
    if (args['repeat_type'] != null) {
      final repeatType = _parseRepeatType(args['repeat_type'] as String?);
      changes['repeat_type'] = repeatType.wire;
      changes['repeat_rule'] = _parseRepeatRule(
        repeatType,
        args['repeat_rule'],
      )?.toJson();
      before['repeat_type'] = definition.repeatLabel;
    }
    if (args.containsKey('expires_at')) {
      final expires = _parseDateTime(args['expires_at'] as String?);
      changes['expires_at'] = expires == null
          ? null
          : DateTimeUtils.formatIsoLocal(expires);
      before['expires_at'] = definition.expiresAt == null
          ? null
          : DateTimeUtils.formatDate(definition.expiresAt!);
    }
    final advance = _optionalInt(args['advance_reminder_days']);
    if (args.containsKey('advance_reminder_days')) {
      changes['advance_reminder_days'] = advance;
      before['advance_reminder_days'] = definition.advanceReminderDays;
    }

    if (changes.isEmpty) {
      throw const AppException(AppErrorType.validation, '没有可修改的字段');
    }
    if (scope == 'instance') {
      final allowed = <String>{'reminder_at', 'reminder_text'};
      if (changes.keys.any((key) => !allowed.contains(key))) {
        throw const AppException(
          AppErrorType.validation,
          '仅修改本次任务时只支持调整提醒时间；修改标题、分类或重复规则请使用 scope=series',
        );
      }
    }

    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': definition.id,
      'title': instance.titleSnapshot,
      'scope': scope,
      'changes': changes,
      'before': before,
      // 执行记录版本：防止确认前用户修改了这条记录。
      'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
      // 任务定义版本：scope=series 会改动定义，必须同时校验。
      'target_task_updated_at': definition.updatedAt.millisecondsSinceEpoch,
    };
  }

  Future<Map<String, dynamic>> deleteTask(Map<String, dynamic> args) async {
    final instance = await _requireInstance(args);
    final definition = await _requireDefinition(instance.taskId);
    final mode = _parseDeleteMode(args['mode']);

    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': definition.id,
      'title': instance.titleSnapshot,
      'category_name': instance.categoryLabel,
      'reminder_text': DateTimeUtils.formatDateTime(instance.reminderAt),
      'status': instance.status.label,
      'recurring': definition.isRecurring,
      'mode': mode,
      'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
      // stop_repeat / soft_delete 会改动任务定义，需要定义版本校验。
      'target_task_updated_at': definition.updatedAt.millisecondsSinceEpoch,
    };
  }

  Future<Map<String, dynamic>> completeTask(Map<String, dynamic> args) async {
    final instance = await _requireInstance(args);
    if (!instance.isOpen) {
      throw const AppException(AppErrorType.validation, '该任务已结束，无需完成');
    }
    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': instance.taskId,
      'title': instance.titleSnapshot,
      'category_name': instance.categoryLabel,
      'reminder_text': DateTimeUtils.formatDateTime(instance.reminderAt),
      'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
    };
  }

  Future<Map<String, dynamic>> snoozeTask(Map<String, dynamic> args) async {
    final instance = await _requireInstance(args);
    if (!instance.isOpen) {
      throw const AppException(AppErrorType.validation, '该任务已结束，无法延迟');
    }
    final option = _parseSnoozeOption(args);
    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': instance.taskId,
      'title': instance.titleSnapshot,
      'option': option.name,
      'option_label': option.label,
      'reminder_at': DateTimeUtils.formatIsoLocal(
        option.resolve(DateTime.now()),
      ),
      'reminder_text': DateTimeUtils.formatDateTime(
        option.resolve(DateTime.now()),
      ),
      'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
    };
  }

  Future<Map<String, dynamic>> createNextTask(Map<String, dynamic> args) async {
    return _buildNextPlan(args, completeSource: false);
  }

  Future<Map<String, dynamic>> completeAndCreateNext(
    Map<String, dynamic> args,
  ) async {
    return _buildNextPlan(args, completeSource: true);
  }

  Future<Map<String, dynamic>> _buildNextPlan(
    Map<String, dynamic> args, {
    required bool completeSource,
  }) async {
    final instance = await _requireInstance(args);
    if (completeSource && instance.isCompleted) {
      throw const AppException(AppErrorType.validation, '该任务已完成');
    }
    if (instance.status == TaskStatus.cancelled) {
      throw const AppException(AppErrorType.validation, '该任务已取消');
    }
    final category = await _categoryService.find(instance.categoryId);
    final explicit = _parseDateTime(args['reminder_at'] as String?);
    final base = instance.completedAt ?? DateTime.now();
    final reminder =
        explicit ?? _reminderStrategy.defaultReminderAt(category, base: base);
    if (reminder == null) {
      throw AppException(
        AppErrorType.validation,
        '分类「${instance.categoryLabel}」没有默认提醒策略，请确认下一次提醒时间',
      );
    }

    return <String, dynamic>{
      'instance_id': instance.id,
      'task_id': instance.taskId,
      'title': instance.titleSnapshot,
      'category_name': instance.categoryLabel,
      'strategy_label': category?.strategyLabel ?? '手动选择',
      'reminder_at': DateTimeUtils.formatIsoLocal(reminder),
      'reminder_text': DateTimeUtils.formatDateTime(reminder),
      'expires_at': _parseDateTime(args['expires_at'] as String?) == null
          ? null
          : DateTimeUtils.formatIsoLocal(
              _parseDateTime(args['expires_at'] as String?)!,
            ),
      'advance_reminder_days': _optionalInt(args['advance_reminder_days']),
      'complete_source': completeSource,
      'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
      'target_task_updated_at': (await _requireDefinition(
        instance.taskId,
      )).updatedAt.millisecondsSinceEpoch,
    };
  }

  // ------------------------------------------------------------ 批量操作

  Future<Map<String, dynamic>> batchCreateTasks(
    Map<String, dynamic> args,
  ) async {
    final raw = args['tasks'];
    if (raw is! List || raw.isEmpty) {
      throw const AppException(AppErrorType.validation, '批量新增需要至少一条任务');
    }
    if (raw.length > AppConstants.maxBatchOperations) {
      throw AppException(
        AppErrorType.validation,
        '单次批量操作最多 ${AppConstants.maxBatchOperations} 条任务',
      );
    }
    final plans = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw const AppException(AppErrorType.validation, '批量任务参数格式不正确');
      }
      plans.add(await createTask(item));
    }
    return <String, dynamic>{'tasks': plans, 'count': plans.length};
  }

  Future<Map<String, dynamic>> batchDeleteTasks(
    Map<String, dynamic> args,
  ) async {
    final raw = args['instance_ids'];
    if (raw is! List || raw.isEmpty) {
      throw const AppException(AppErrorType.validation, '批量删除需要至少一条任务');
    }
    if (raw.length > AppConstants.maxBatchOperations) {
      throw AppException(
        AppErrorType.validation,
        '单次批量操作最多 ${AppConstants.maxBatchOperations} 条任务',
      );
    }
    final mode = _parseDeleteMode(args['mode']);
    final items = <Map<String, dynamic>>[];
    for (final value in raw) {
      if (value is! String || value.trim().isEmpty) continue;
      final instance = await _repository.findInstance(value.trim());
      if (instance == null) continue;
      final definition = await _repository.findDefinition(instance.taskId);
      items.add(<String, dynamic>{
        'instance_id': instance.id,
        'title': instance.titleSnapshot,
        'reminder_text': DateTimeUtils.formatDateTime(instance.reminderAt),
        // 批量操作必须逐个目标校验版本，不能只看第一条。
        'target_updated_at': instance.updatedAt.millisecondsSinceEpoch,
        'target_task_updated_at':
            definition?.updatedAt.millisecondsSinceEpoch ??
            instance.updatedAt.millisecondsSinceEpoch,
      });
    }
    if (items.isEmpty) {
      throw const AppException(AppErrorType.validation, '没有找到需要删除的任务');
    }
    return <String, dynamic>{
      'items': items,
      'count': items.length,
      'mode': mode,
    };
  }

  // ------------------------------------------------------------ 解析工具

  Future<TaskInstance> _requireInstance(Map<String, dynamic> args) async {
    final instanceId = _optionalString(args, 'instance_id');
    if (instanceId != null) {
      final instance = await _repository.findInstance(instanceId);
      if (instance == null) {
        throw const AppException(AppErrorType.validation, '任务记录不存在或已被删除');
      }
      return instance;
    }
    final taskId = _optionalString(args, 'task_id');
    if (taskId == null) {
      throw const AppException(AppErrorType.validation, '缺少 instance_id 参数');
    }
    final instances = await _repository.historyOfTask(taskId);
    final open = instances.where((item) => item.isOpen).toList(growable: false);
    if (open.isEmpty) {
      if (instances.isEmpty) {
        throw const AppException(AppErrorType.validation, '任务不存在');
      }
      return instances.first;
    }
    return open.first;
  }

  Future<TaskDefinition> _requireDefinition(String taskId) async {
    final definition = await _repository.findDefinition(taskId);
    if (definition == null) {
      throw const AppException(AppErrorType.validation, '任务不存在或已被删除');
    }
    return definition;
  }

  Future<TaskCategory> _resolveCategory(
    String? categoryId,
    String? categoryName,
  ) async {
    if (categoryId != null && categoryId.trim().isNotEmpty) {
      return _categoryService.requireEnabled(categoryId.trim());
    }
    if (categoryName != null && categoryName.trim().isNotEmpty) {
      final keyword = categoryName.trim();
      final categories = await _categoryService.list(enabledOnly: true);
      final exact = categories.where((item) => item.name == keyword);
      if (exact.isNotEmpty) return exact.first;
      final fuzzy = categories.where(
        (item) => item.name.contains(keyword) || keyword.contains(item.name),
      );
      if (fuzzy.isNotEmpty) return fuzzy.first;
    }
    // 无法匹配时默认「其他」。
    return _categoryService.requireEnabled(TaskCategory.otherId);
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

  int? _optionalInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  DateTime? _parseDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().replaceAll(' ', 'T');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) {
      throw AppException(
        AppErrorType.validation,
        '时间格式不正确（应为 yyyy-MM-dd HH:mm）：$raw',
      );
    }
    return parsed.isUtc ? parsed.toLocal() : parsed;
  }

  RepeatType _parseRepeatType(String? raw) {
    switch ((raw ?? 'none').trim().toLowerCase()) {
      case 'weekly':
      case 'week':
      case '每周':
        return RepeatType.weekly;
      case 'monthly':
      case 'month':
      case '每月':
        return RepeatType.monthly;
      default:
        return RepeatType.none;
    }
  }

  RepeatRule? _parseRepeatRule(RepeatType type, Object? raw) {
    if (!type.isRecurring) return null;
    final map = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    if (type == RepeatType.weekly) {
      final weekday = _optionalInt(map['weekday']) ?? _optionalInt(raw);
      if (weekday == null || weekday < 1 || weekday > 7) {
        throw const AppException(
          AppErrorType.validation,
          '每周重复需要提供 weekday（1=周一 … 7=周日）',
        );
      }
      return RepeatRule.weekly(weekday);
    }
    final day = _optionalInt(map['day']) ?? _optionalInt(raw);
    if (day == null || day < 1 || day > 31) {
      throw const AppException(AppErrorType.validation, '每月重复需要提供 day（1~31）');
    }
    return RepeatRule.monthly(day);
  }

  SnoozeOption _parseSnoozeOption(Map<String, dynamic> args) {
    final raw = (args['option'] as String?)?.trim().toLowerCase();
    switch (raw) {
      case 'tenminutes':
      case '10m':
      case '10_minutes':
        return SnoozeOption.tenMinutes;
      case 'onehour':
      case '1h':
      case '1_hour':
        return SnoozeOption.oneHour;
      case 'oneweek':
      case '1w':
      case '1_week':
        return SnoozeOption.oneWeek;
      case 'onemonth':
      case '1month':
      case '1_month':
        return SnoozeOption.oneMonth;
      case 'threemonths':
      case '3month':
      case '3_month':
        return SnoozeOption.threeMonths;
    }
    final minutes = _optionalInt(args['minutes']);
    if (minutes != null) {
      if (minutes <= 10) return SnoozeOption.tenMinutes;
      if (minutes <= 60) return SnoozeOption.oneHour;
      if (minutes <= 7 * 24 * 60) return SnoozeOption.oneWeek;
    }
    throw const AppException(
      AppErrorType.validation,
      '延迟选项仅支持 10 分钟后 / 1 小时后 / 1 星期后 / 1 个月后 / 3 个月后',
    );
  }

  String _parseDeleteMode(Object? raw) {
    final value = raw is String ? raw.trim().toLowerCase() : '';
    switch (value) {
      case 'stop_repeat':
        return 'stop_repeat';
      case 'soft_delete':
      case 'delete':
        return 'soft_delete';
      default:
        return 'cancel';
    }
  }
}
