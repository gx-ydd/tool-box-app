import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../tasks/data/models/task_category.dart';
import '../../../tasks/domain/services/task_change_notifier.dart';
import '../../../tasks/presentation/widgets/category_icon.dart';

/// 任务分类管理页：查看、新增、编辑、排序、启停与恢复默认策略。
class CategoryManagePage extends ConsumerWidget {
  const CategoryManagePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(taskCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('任务分类管理')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push(RoutePath.categoryNew);
          _reload(ref);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('新增分类'),
      ),
      body: categoriesAsync.when(
        loading: () => const LoadingView(message: '正在加载分类…'),
        error: (error, _) => ErrorState(
          message: '加载分类失败',
          onRetry: () => ref.invalidate(taskCategoriesProvider),
        ),
        data: (categories) {
          if (categories.isEmpty) {
            return const EmptyState(
              icon: Icons.category_outlined,
              title: '暂无任务分类',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              96,
            ),
            itemCount: categories.length + 1,
            itemBuilder: (itemContext, index) {
              if (index == categories.length) {
                return Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: Text(
                    '内置分类不允许删除，可停用或修改提醒策略；已被任务使用的自定义分类请改为停用。',
                    style: Theme.of(itemContext).textTheme.bodySmall?.copyWith(
                      color: Theme.of(itemContext).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              final category = categories[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _CategoryTile(
                  category: category,
                  canMoveUp: index > 0,
                  canMoveDown: index < categories.length - 1,
                  onMoveUp: () => _move(itemContext, ref, category, up: true),
                  onMoveDown: () =>
                      _move(itemContext, ref, category, up: false),
                  onToggle: (enabled) =>
                      _toggle(itemContext, ref, category, enabled),
                  onEdit: () async {
                    await itemContext.push(
                      RoutePath.categoryEditOf(category.id),
                    );
                    _reload(ref);
                  },
                  onReset: category.isSystem
                      ? () => _reset(itemContext, ref, category)
                      : null,
                  onDelete: category.isSystem
                      ? null
                      : () => _delete(itemContext, ref, category),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _reload(WidgetRef ref) {
    ref.invalidate(taskCategoriesProvider);
    ref.invalidate(enabledTaskCategoriesProvider);
    ref.read(taskChangeNotifierProvider).notify(TaskChangeType.categoryUpdated);
  }

  Future<void> _move(
    BuildContext context,
    WidgetRef ref,
    TaskCategory category, {
    required bool up,
  }) async {
    try {
      await ref.read(taskCategoryServiceProvider).move(category.id, up: up);
      _reload(ref);
    } on AppException catch (error) {
      if (context.mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    TaskCategory category,
    bool enabled,
  ) async {
    try {
      await ref
          .read(taskCategoryServiceProvider)
          .setEnabled(category.id, enabled);
      _reload(ref);
    } on AppException catch (error) {
      if (context.mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    TaskCategory category,
  ) async {
    try {
      await ref.read(taskCategoryServiceProvider).resetStrategy(category.id);
      _reload(ref);
      if (context.mounted) {
        showAppSnack(context, '已恢复「${category.name}」的默认提醒策略');
      }
    } on AppException catch (error) {
      if (context.mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    TaskCategory category,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除分类',
      message: '删除后无法恢复。若该分类已被任务使用，请改为停用。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(taskCategoryServiceProvider).delete(category.id);
      _reload(ref);
      if (context.mounted) showAppSnack(context, '分类已删除');
    } on AppException catch (error) {
      if (context.mounted) showAppSnack(context, error.message, isError: true);
    }
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggle,
    required this.onEdit,
    required this.onReset,
    required this.onDelete,
  });

  final TaskCategory category;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback? onReset;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = Color(category.color);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Icon(
                CategoryIcons.of(category.icon),
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          category.name,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (category.isSystem) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          '内置',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (!category.isEnabled) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          '已停用',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    category.strategyLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: category.isEnabled,
              onChanged: category.isOther ? null : onToggle,
            ),
            PopupMenuButton<String>(
              tooltip: AppStrings.more,
              onSelected: (value) {
                switch (value) {
                  case 'edit':
                    onEdit();
                    return;
                  case 'up':
                    onMoveUp();
                    return;
                  case 'down':
                    onMoveDown();
                    return;
                  case 'reset':
                    onReset?.call();
                    return;
                  case 'delete':
                    onDelete?.call();
                    return;
                }
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(value: 'edit', child: Text('编辑')),
                PopupMenuItem<String>(
                  value: 'up',
                  enabled: canMoveUp,
                  child: const Text('上移'),
                ),
                PopupMenuItem<String>(
                  value: 'down',
                  enabled: canMoveDown,
                  child: const Text('下移'),
                ),
                if (onReset != null)
                  const PopupMenuItem<String>(
                    value: 'reset',
                    child: Text('恢复默认提醒策略'),
                  ),
                if (onDelete != null)
                  PopupMenuItem<String>(
                    value: 'delete',
                    child: Text(
                      '删除',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
