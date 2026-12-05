import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../tasks/data/models/reminder_unit.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/presentation/widgets/category_icon.dart';

/// 任务分类新增 / 编辑页。
class CategoryEditPage extends ConsumerStatefulWidget {
  const CategoryEditPage({super.key, this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<CategoryEditPage> createState() => _CategoryEditPageState();
}

class _CategoryEditPageState extends ConsumerState<CategoryEditPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _valueController = TextEditingController();
  final TextEditingController _advanceController = TextEditingController();

  TaskCategory? _category;
  String _icon = 'other';
  int _color = CategoryPalette.colors.first;
  ReminderUnit _unit = ReminderUnit.none;
  int _hour = 9;
  int _minute = 0;
  bool _enabled = true;
  bool _loading = false;
  bool _saving = false;
  String? _loadError;

  bool get _isEditing => widget.categoryId != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      _load();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _valueController.dispose();
    _advanceController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final category = await ref
        .read(taskCategoryRepositoryProvider)
        .find(widget.categoryId!);
    if (!mounted) return;
    if (category == null) {
      setState(() {
        _loading = false;
        _loadError = '分类不存在或已被删除';
      });
      return;
    }
    setState(() {
      _category = category;
      _nameController.text = category.name;
      _descriptionController.text = category.description ?? '';
      _valueController.text = category.defaultReminderValue?.toString() ?? '';
      _advanceController.text = category.advanceReminderDays?.toString() ?? '';
      _icon = category.icon;
      _color = category.color;
      _unit = category.defaultReminderUnit;
      _hour = category.defaultReminderHour;
      _minute = category.defaultReminderMinute;
      _enabled = category.isEnabled;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑分类' : '新增分类'),
        actions: <Widget>[
          if (_isEditing && (_category?.isSystem ?? false))
            TextButton(
              onPressed: _saving ? null : _resetToDefault,
              child: const Text('恢复默认'),
            ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存'),
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(message: '正在加载分类…');
    if (_loadError != null) {
      return ErrorState(message: _loadError!, onRetry: _load);
    }
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: <Widget>[
          TextFormField(
            controller: _nameController,
            maxLength: 20,
            decoration: const InputDecoration(
              labelText: '分类名称',
              counterText: '',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return '请输入分类名称';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            controller: _descriptionController,
            maxLines: 2,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: '分类说明（可选）',
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('图标', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final key in CategoryIcons.keys)
                InkWell(
                  onTap: () => setState(() => _icon = key),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _icon == key
                          ? Color(_color).withValues(alpha: 0.18)
                          : theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(
                        color: _icon == key
                            ? Color(_color)
                            : Colors.transparent,
                      ),
                    ),
                    child: Icon(
                      CategoryIcons.of(key),
                      size: 20,
                      color: _icon == key
                          ? Color(_color)
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('颜色', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final value in CategoryPalette.colors)
                InkWell(
                  onTap: () => setState(() => _color = value),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(value),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == value
                            ? theme.colorScheme.onSurface
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: _color == value
                        ? const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('默认提醒策略', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              SizedBox(
                width: 84,
                child: TextFormField(
                  controller: _valueController,
                  keyboardType: TextInputType.number,
                  enabled: _unit.isActive,
                  decoration: const InputDecoration(
                    labelText: '数量',
                    isDense: true,
                  ),
                  validator: (value) {
                    if (!_unit.isActive) return null;
                    final amount = int.tryParse((value ?? '').trim());
                    if (amount == null || amount <= 0) return '请输入数量';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: DropdownButtonFormField<ReminderUnit>(
                  isExpanded: true,
                  initialValue: _unit,
                  decoration: const InputDecoration(
                    labelText: '单位',
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<ReminderUnit>>[
                    for (final unit in ReminderUnit.values)
                      DropdownMenuItem<ReminderUnit>(
                        value: unit,
                        child: Text(unit.isActive ? unit.label : '不设置'),
                      ),
                  ],
                  onChanged: (unit) {
                    if (unit == null) return;
                    setState(() {
                      _unit = unit;
                      if (unit.isActive && _valueController.text.isEmpty) {
                        _valueController.text = '1';
                      }
                    });
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: _unit.isActive ? _pickTime : null,
                icon: const Icon(Icons.access_time_rounded, size: 16),
                label: Text(_timeLabel),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(96, 48),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _unit.isActive
                ? '提醒时间为 ${_unit.describe(int.tryParse(_valueController.text.trim()) ?? 1)}的 $_timeLabel'
                : '未设置默认策略时，新增任务需要手动选择提醒时间',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            controller: _advanceController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '建议提前提醒天数（可选）',
              helperText: '用于证书、续费类任务的到期提醒建议',
              isDense: true,
            ),
          ),
          if (_isEditing && !(_category?.isOther ?? false)) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('启用该分类'),
              subtitle: const Text('停用后不会再出现在任务录入选择器中'),
              value: _enabled,
              onChanged: (value) => setState(() => _enabled = value),
            ),
          ],
        ],
      ),
    );
  }

  String get _timeLabel {
    final hour = _hour.toString().padLeft(2, '0');
    final minute = _minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      helpText: '选择默认提醒时间',
    );
    if (picked == null) return;
    setState(() {
      _hour = picked.hour;
      _minute = picked.minute;
    });
  }

  Future<void> _resetToDefault() async {
    final category = _category;
    if (category == null) return;
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(taskCategoryServiceProvider)
          .resetStrategy(category.id);
      if (!mounted) return;
      ref.invalidate(taskCategoriesProvider);
      ref.invalidate(enabledTaskCategoriesProvider);
      setState(() {
        _category = updated;
        _unit = updated.defaultReminderUnit;
        _valueController.text = updated.defaultReminderValue?.toString() ?? '';
        _hour = updated.defaultReminderHour;
        _minute = updated.defaultReminderMinute;
        _advanceController.text = updated.advanceReminderDays?.toString() ?? '';
        _saving = false;
      });
      showAppSnack(context, '已恢复默认提醒策略');
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    final value = _unit.isActive
        ? int.tryParse(_valueController.text.trim())
        : null;
    final advance = int.tryParse(_advanceController.text.trim());

    try {
      final service = ref.read(taskCategoryServiceProvider);
      if (_isEditing) {
        final current = _category!;
        await service.update(
          current.copyWith(
            name: _nameController.text,
            description: () => _descriptionController.text,
            icon: _icon,
            color: _color,
            defaultReminderValue: () => value,
            defaultReminderUnit: _unit,
            defaultReminderHour: _hour,
            defaultReminderMinute: _minute,
            advanceReminderDays: () => advance,
            isEnabled: _enabled,
          ),
        );
      } else {
        await service.createCustom(
          name: _nameController.text,
          description: _descriptionController.text,
          icon: _icon,
          color: _color,
          defaultReminderValue: value,
          defaultReminderUnit: _unit,
          defaultReminderHour: _hour,
          defaultReminderMinute: _minute,
          advanceReminderDays: advance,
        );
      }
      ref.invalidate(taskCategoriesProvider);
      ref.invalidate(enabledTaskCategoriesProvider);
      if (!mounted) return;
      showAppSnack(context, _isEditing ? '分类已更新' : '分类已创建');
      context.pop();
    } on AppException catch (error) {
      if (!mounted) return;
      showAppSnack(context, error.message, isError: true);
    } on Object {
      if (!mounted) return;
      showAppSnack(context, AppStrings.operationFailed, isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
