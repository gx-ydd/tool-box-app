import '../../../../core/exceptions/app_exception.dart';
import '../../data/dao/task_category_dao.dart';
import '../../data/models/builtin_categories.dart';
import '../../data/models/reminder_unit.dart';
import '../../data/models/task_category.dart';

/// 任务分类业务服务：负责分类的增删改查、启停、排序与策略恢复。
///
/// 规则：
/// - 内置分类不允许删除，只允许停用与修改策略；
/// - 已被任务使用的自定义分类不允许物理删除；
/// - 「其他」始终启用，作为兜底分类；
/// - 分类改名只影响后续展示，历史执行记录使用名称快照。
class TaskCategoryService {
  TaskCategoryService({required TaskCategoryDao dao}) : _dao = dao;

  final TaskCategoryDao _dao;

  static const int _maxNameLength = 20;

  /// 幂等写入内置分类，重复调用不会产生重复数据。
  Future<void> ensureSeeded() async {
    await _dao.insertAll(BuiltinCategories.build());
  }

  Future<List<TaskCategory>> list({bool enabledOnly = false}) =>
      _dao.findAll(enabledOnly: enabledOnly);

  Future<TaskCategory?> find(String id) => _dao.findById(id);

  /// 读取并校验分类可用性，任务录入与 AI 工具共用。
  Future<TaskCategory> requireEnabled(String id) async {
    final category = await _dao.findById(id);
    if (category == null) {
      throw const AppException(AppErrorType.validation, '任务分类不存在');
    }
    if (!category.isEnabled) {
      throw AppException(
        AppErrorType.validation,
        '分类「${category.name}」已停用，请选择其他分类',
      );
    }
    return category;
  }

  /// 新增自定义分类。
  Future<TaskCategory> createCustom({
    required String name,
    String? description,
    String icon = 'other',
    int color = 0xFF5F6368,
    int? defaultReminderValue,
    ReminderUnit defaultReminderUnit = ReminderUnit.none,
    int defaultReminderHour = 9,
    int defaultReminderMinute = 0,
    int? advanceReminderDays,
  }) async {
    final normalized = _validateName(name);
    await _ensureNameAvailable(normalized);
    _validateStrategy(
      unit: defaultReminderUnit,
      value: defaultReminderValue,
      hour: defaultReminderHour,
      minute: defaultReminderMinute,
      advanceDays: advanceReminderDays,
    );

    final now = DateTime.now();
    final maxOrder = await _dao.maxSortOrder();
    final category = TaskCategory(
      id: 'custom_${now.microsecondsSinceEpoch}',
      name: normalized,
      description: _normalizeDescription(description),
      icon: icon,
      color: color,
      defaultReminderValue: defaultReminderValue,
      defaultReminderUnit: defaultReminderUnit,
      defaultReminderHour: defaultReminderHour,
      defaultReminderMinute: defaultReminderMinute,
      advanceReminderDays: advanceReminderDays,
      sortOrder: maxOrder + 10,
      isSystem: false,
      isEnabled: true,
      createdAt: now,
      updatedAt: now,
    );
    await _dao.insert(category);
    return category;
  }

  /// 修改分类；仅更新传入的字段（由 [copyWith] 语义保证）。
  Future<TaskCategory> update(TaskCategory category) async {
    final existing = await _dao.findById(category.id);
    if (existing == null) {
      throw const AppException(AppErrorType.validation, '任务分类不存在');
    }

    final name = _validateName(category.name);
    await _ensureNameAvailable(name, excludeId: category.id);
    _validateStrategy(
      unit: category.defaultReminderUnit,
      value: category.defaultReminderValue,
      hour: category.defaultReminderHour,
      minute: category.defaultReminderMinute,
      advanceDays: category.advanceReminderDays,
    );

    final updated = category.copyWith(
      name: name,
      description: () => _normalizeDescription(category.description),
      updatedAt: DateTime.now(),
    );
    await _dao.update(updated);
    return updated;
  }

  /// 启用/停用分类。「其他」不允许停用。
  Future<void> setEnabled(String id, bool enabled) async {
    final category = await _dao.findById(id);
    if (category == null) {
      throw const AppException(AppErrorType.validation, '任务分类不存在');
    }
    if (category.isOther && !enabled) {
      throw const AppException(AppErrorType.validation, '「其他」分类需保持启用');
    }
    await _dao.update(
      category.copyWith(isEnabled: enabled, updatedAt: DateTime.now()),
    );
  }

  /// 上移/下移一位。
  Future<void> move(String id, {required bool up}) async {
    final categories = await _dao.findAll();
    final index = categories.indexWhere((item) => item.id == id);
    if (index < 0) {
      throw const AppException(AppErrorType.validation, '任务分类不存在');
    }
    final targetIndex = up ? index - 1 : index + 1;
    if (targetIndex < 0 || targetIndex >= categories.length) return;

    // 交换两者位置后重排全部排序号，避免出现相同 sort_order。
    final reordered = List<TaskCategory>.from(categories);
    final current = reordered[index];
    reordered[index] = reordered[targetIndex];
    reordered[targetIndex] = current;

    final orders = <String, int>{
      for (var i = 0; i < reordered.length; i++) reordered[i].id: (i + 1) * 10,
    };
    await _dao.updateSortOrders(orders);
  }

  /// 恢复内置分类的默认提醒策略（名称、图标、颜色保持不变）。
  Future<TaskCategory> resetStrategy(String id) async {
    final category = await _dao.findById(id);
    if (category == null) {
      throw const AppException(AppErrorType.validation, '任务分类不存在');
    }
    if (!category.isSystem) {
      throw const AppException(AppErrorType.validation, '仅内置分类支持恢复默认策略');
    }
    final builtin = BuiltinCategories.byId()[id];
    if (builtin == null) {
      throw const AppException(AppErrorType.validation, '未找到内置分类默认策略');
    }
    final updated = category.copyWith(
      defaultReminderValue: () => builtin.defaultReminderValue,
      defaultReminderUnit: builtin.defaultReminderUnit,
      defaultReminderHour: builtin.defaultReminderHour,
      defaultReminderMinute: builtin.defaultReminderMinute,
      advanceReminderDays: () => builtin.advanceReminderDays,
      updatedAt: DateTime.now(),
    );
    await _dao.update(updated);
    return updated;
  }

  /// 删除自定义分类：内置分类或被任务使用时拒绝。
  Future<void> delete(String id) async {
    final category = await _dao.findById(id);
    if (category == null) return;
    if (category.isSystem) {
      throw const AppException(AppErrorType.validation, '内置分类不允许删除，可改为停用');
    }
    final usage = await _dao.usageCount(id);
    if (usage > 0) {
      throw AppException(
        AppErrorType.validation,
        '该分类已被 $usage 个任务使用，无法删除，请改为停用',
      );
    }
    await _dao.deleteById(id);
  }

  /// 供任务服务使用的分类名称快照。
  Future<String> nameOf(String id) async {
    final category = await _dao.findById(id);
    return category?.name ?? '其他';
  }

  String _validateName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入分类名称');
    }
    if (name.length > _maxNameLength) {
      throw const AppException(
        AppErrorType.validation,
        '分类名称过长（最多 $_maxNameLength 个字符）',
      );
    }
    return name;
  }

  Future<void> _ensureNameAvailable(String name, {String? excludeId}) async {
    final categories = await _dao.findAll();
    final duplicated = categories.any(
      (item) => item.id != excludeId && item.name == name,
    );
    if (duplicated) {
      throw AppException(AppErrorType.validation, '已存在同名分类「$name」');
    }
  }

  String? _normalizeDescription(String? description) {
    final trimmed = description?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.length > 100) {
      throw const AppException(AppErrorType.validation, '分类说明过长（最多 100 个字符）');
    }
    return trimmed;
  }

  void _validateStrategy({
    required ReminderUnit unit,
    required int? value,
    required int hour,
    required int minute,
    required int? advanceDays,
  }) {
    if (unit.isActive) {
      final amount = value ?? 0;
      if (amount <= 0 || amount > 730) {
        throw const AppException(
          AppErrorType.validation,
          '默认提醒数量需在 1 ~ 730 之间',
        );
      }
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw const AppException(AppErrorType.validation, '提醒时间不合法');
    }
    if (advanceDays != null && (advanceDays < 0 || advanceDays > 365)) {
      throw const AppException(AppErrorType.validation, '提前提醒天数需在 0 ~ 365 之间');
    }
  }
}
