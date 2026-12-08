import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/utils/date_time_utils.dart';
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
                    context.l10n.snoozeTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.snoozeDescription,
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
        showAppSnack(context, context.l10n.taskCompleted);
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
                child: Text(
                  context.l10n.taskHandleTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: Text(context.l10n.taskOnlyComplete),
                subtitle: Text(context.l10n.taskOnlyCompleteSubtitle),
                onTap: () => Navigator.of(sheetContext).pop('complete'),
              ),
              ListTile(
                leading: const Icon(Icons.autorenew_rounded),
                title: Text(context.l10n.taskCompleteAndGenerate),
                subtitle: Text(context.l10n.taskCompleteAndGenerateSubtitle),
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
        context.l10n.taskGeneratedNext(
          DateTimeUtils.formatDateTime(result.instance.reminderAt),
        ),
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
        context.l10n.taskGeneratedNext(
          DateTimeUtils.formatDateTime(result.instance.reminderAt),
        ),
      );
    }
    return true;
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
        showAppSnack(context, context.l10n.snoozedMessage);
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
      title: context.l10n.taskCancelThis,
      message: context.l10n.taskCancelMessage,
      confirmText: context.l10n.taskCancelThis,
      destructive: true,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).cancel(instance.id);
      if (context.mounted) {
        showAppSnack(context, context.l10n.taskCancelled);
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
      title: context.l10n.commonDelete,
      message: context.l10n.taskDeleteMessage,
      confirmText: context.l10n.commonDelete,
      destructive: true,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).deleteTask(taskId);
      if (context.mounted) {
        showAppSnack(context, context.l10n.taskDeleted);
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
      title: context.l10n.stopRepeat,
      message: context.l10n.stopRepeatConfirm,
      confirmText: context.l10n.commonOk,
    );
    if (!confirmed) return false;
    try {
      await ref.read(taskActionControllerProvider).stopRepeat(taskId);
      if (context.mounted) {
        showAppSnack(context, context.l10n.repeatStopped);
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
