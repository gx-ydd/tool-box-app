import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/app_providers.dart';
import '../../app/router/app_router.dart';
import '../../app/router/route_path.dart';
import '../../core/constants/app_strings.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/logger_utils.dart';
import '../../core/widgets/app_dialogs.dart';
import '../../features/tasks/presentation/providers/task_list_providers.dart';

/// 通知与生命周期协调器。
///
/// 职责：
/// - 监听通知点击/按钮操作并跳转到对应任务；
/// - App 回到前台时修复通知调度、刷新列表；
/// - 处理冷启动时由通知拉起的场景。
class NotificationCoordinator extends ConsumerStatefulWidget {
  const NotificationCoordinator({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NotificationCoordinator> createState() =>
      _NotificationCoordinatorState();
}

class _NotificationCoordinatorState
    extends ConsumerState<NotificationCoordinator>
    with WidgetsBindingObserver {
  StreamSubscription<NotificationTap>? _subscription;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final notificationService = ref.read(notificationServiceProvider);
    _subscription = notificationService.taps.listen(_handleTap);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final launchTap = notificationService.consumeLaunchTap();
      if (launchTap != null) {
        _handleTap(launchTap);
      }
      unawaited(_recover());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationStatusProvider);
      unawaited(_recover());
    }
  }

  /// 补齐执行记录并校准系统通知。
  Future<void> _recover() async {
    if (_recovering) return;
    _recovering = true;
    try {
      await ref.read(taskServiceProvider).recoverOnStartup();
      ref.invalidate(notificationStatusProvider);
      await ref.read(pendingTasksProvider.notifier).refresh();
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('恢复通知调度失败', error: error, stackTrace: stackTrace);
    } finally {
      _recovering = false;
    }
  }

  Future<void> _handleTap(NotificationTap tap) async {
    final router = ref.read(routerProvider);
    try {
      if (tap.isComplete) {
        await ref.read(taskServiceProvider).completeInstance(tap.instanceId);
        await ref.read(pendingTasksProvider.notifier).refresh();
        ref.invalidate(allTasksProvider);
        _showMessage(AppStrings.taskCompleted);
        return;
      }

      if (tap.isSnooze) {
        router.push('${RoutePath.taskDetailOf(tap.instanceId)}?snooze=1');
        return;
      }

      router.push(RoutePath.taskDetailOf(tap.instanceId));
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('处理通知操作失败', error: error, stackTrace: stackTrace);
      // 记录不存在（可能已删除）时，退化为打开详情页由页面提示。
      router.push(RoutePath.taskDetailOf(tap.instanceId));
    }
  }

  void _showMessage(String message) {
    final context = AppRouter.rootNavigatorKey.currentContext;
    if (context == null) return;
    showAppSnack(context, message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
