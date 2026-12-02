import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../data/models/snooze_option.dart';
import '../../data/models/task_instance.dart';
import '../providers/task_list_providers.dart';
import 'generate_next_task_sheet.dart';

/// 延迟提醒选项面板。
Future<SnoozeOption?> showSnoozeSheet(BuildContext context) {
  return showModalBottomSheet<SnoozeOption>(
    context: context,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    AppStrings.snoozeTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.snoozeDescription,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            for (final option in SnoozeOption.values)
              ListTile(
                title: Text(option.label),
                leading: const Icon(Icons.snooze_rounded),
                onTap: () => Navigator.of(sheetContext).pop(option),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      );
    },
  );
}

/// 任务操作统一入口。
///
/// 集中处理确认弹窗、错误提示与列表刷新，避免各页面重复实现。
class TaskActions {
  TaskActions._();

  /// 标记完成。
  static Future<bool> complete(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    try {
      await ref.read(taskActionControllerProvider).complete(instance.id);
      if (context.mounted) {
        showAppSnack(context, AppStrings.taskCompleted);
      }
      return true;
    } on AppException catch (error) {
      if (context.mounted) {
        showAppSnack(context, error.message, isError: true);
      }
      return false;
    }
  }

  /// 完成确认：可选择仅完成，或完成并生成下次待办。
  static Future<bool> completeWithOptions(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Text('处理运维任务', style: theme.textTheme.titleMedium),
              ),
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: const Text('仅标记完成'),
                subtitle: const Text('本次任务结束，不生成新的待办'),
                onTap: () => Navigator.of(sheetContext).pop('complete'),
              ),
              ListTile(
                leading: const Icon(Icons.autorenew_rounded),
                title: const Text('完成并生成下次待办'),
                subtitle: const Text('按分类策略自动安排下一次提醒'),
                onTap: () => Navigator.of(sheetContext).pop('next'),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );
    if (choice == null) return false;
    if (!context.mounted) return false;
    if (choice == 'next') {
      return completeAndGenerate(context, ref, instance);
    }
    return complete(context, ref, instance);
  }

  /// 完成并生成下次待办。
  static Future<bool> completeAndGenerate(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    final result = await showGenerateNextSheet(
      context,
      ref,
      instance: instance,
      completeSource: true,
    );
    if (result == null) return false;
    if (context.mounted) {
      showAppSnack(
        context,
        '已生成下次待办，将于 ${_formatAt(result.instance.reminderAt)} 提醒。',
      );
    }
    return true;
  }

  /// 生成下次待办（不改变原任务状态）。
  static Future<bool> generateNext(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    final result = await showGenerateNextSheet(
      context,
      ref,
      instance: instance,
      completeSource: false,
    );
    if (result == null) return false;
    if (context.mounted) {
      showAppSnack(
        context,
        '已生成下次待办，将于 ${_formatAt(result.instance.reminderAt)} 提醒。',
      );
    }
    return true;
  }

  static String _formatAt(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year} 年 ${local.month} 月 ${local.day} 日 $hour:$minute';
  }

  /// 延迟提醒。
  static Future<bool> snooze(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    final option = await showSnoozeSheet(context);
    if (option == null) return false;
    try {
      await ref.read(taskActionControllerProvider).snooze(instance.id, option);
      if (context.mounted) {
        showAppSnack(context, AppStrings.snoozedMessage);
      }
      return true;
    } on AppException catch (error) {
      if (context.mounted) {
        showAppSnack(context, error.message, isError: true);
      }
      return false;
    }
  }

  /// 取消本次任务。
  static Future<bool> cancel(
    BuildContext context,
    WidgetRef ref,
    TaskInstance instance,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.cancelTask,
      message: '取消后本次任务不再提醒，也不会计入完成数量。',
      confirmText: AppStrings.cancelTask,
      destructive: true,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).cancel(instance.id);
      if (context.mounted) {
        showAppSnack(context, AppStrings.cancelled);
      }
      return true;
    } on AppException catch (error) {
      if (context.mounted) {
        showAppSnack(context, error.message, isError: true);
      }
      return false;
    }
  }

  /// 删除任务（保留历史记录）。
  static Future<bool> deleteTask(
    BuildContext context,
    WidgetRef ref,
    String taskId,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.delete,
      message: '删除后将取消所有未处理的提醒，并停止后续周期生成；已完成的历史记录会保留。',
      confirmText: AppStrings.delete,
      destructive: true,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).deleteTask(taskId);
      if (context.mounted) {
        showAppSnack(context, AppStrings.taskDeleted);
      }
      return true;
    } on AppException catch (error) {
      if (context.mounted) {
        showAppSnack(context, error.message, isError: true);
      }
      return false;
    }
  }

  /// 停止重复提醒。
  static Future<bool> stopRepeat(
    BuildContext context,
    WidgetRef ref,
    String taskId,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: AppStrings.stopRepeat,
      message: AppStrings.stopRepeatConfirm,
      confirmText: AppStrings.ok,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).stopRepeat(taskId);
      if (context.mounted) {
        showAppSnack(context, AppStrings.repeatStopped);
      }
      return true;
    } on AppException catch (error) {
      if (context.mounted) {
        showAppSnack(context, error.message, isError: true);
      }
      return false;
    }
  }
}
