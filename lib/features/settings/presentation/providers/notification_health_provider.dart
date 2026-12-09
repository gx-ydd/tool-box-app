import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../tasks/data/models/task_instance.dart';

/// 提醒健康检查所需的聚合数据。
class NotificationHealth {
  const NotificationHealth({
    required this.permission,
    required this.timezone,
    required this.serviceInitialized,
    required this.openTasks,
    required this.futureTasks,
    required this.registered,
    required this.androidSdkInt,
    required this.failed,
    required this.deferred,
    required this.expired,
    required this.waiting,
    required this.failures,
    this.androidLabel,
    this.ignoringBatteryOptimizations,
    this.backgroundRestricted,
    this.lastReconcileAt,
    this.lastReconcileSummary,
    this.nextReminderAt,
  });

  final NotificationPermissionStatus permission;
  final String timezone;
  final bool serviceInitialized;

  /// 未处理的执行记录总数（含逾期）。
  final int openTasks;

  /// 提醒时间在未来的未处理记录数。
  final int futureTasks;

  /// 系统里真实存在的待调度通知数。
  final int registered;

  /// Android SDK 版本；非 Android 或无法读取时为 `null`。
  final int? androidSdkInt;

  /// 版本与包名描述，用于排查与展示。
  final String? androidLabel;

  /// `pending`（含超出滚动窗口）的未处理记录数。
  final int failed;
  final int deferred;
  final int expired;

  /// 当前等待调度数量：未来需要提醒但尚未注册。
  final int waiting;

  /// 无法检测时为 `null`，界面必须展示「未知」。
  final bool? ignoringBatteryOptimizations;
  final bool? backgroundRestricted;

  final DateTime? lastReconcileAt;
  final String? lastReconcileSummary;
  final DateTime? nextReminderAt;

  final List<TaskInstance> failures;

  static int waitingOf({required int futureTasks, required int registered}) {
    return math.max(0, futureTasks - registered);
  }
}

/// 提醒健康检查数据源。
///
/// 所有数字都来自 SQLite 或系统插件，不做推测；
/// 厂商私有后台限制没有统一 API，一律返回 `null`（未知）。
final notificationHealthProvider =
    FutureProvider.autoDispose<NotificationHealth>((ref) async {
      final notificationService = ref.watch(notificationServiceProvider);
      final systemSettings = ref.watch(systemSettingsServiceProvider);
      final instanceDao = ref.watch(taskInstanceDaoProvider);
      final reconcile = ref.watch(notificationReconcileServiceProvider);
      final timezoneService = ref.watch(timezoneServiceProvider);

      final permission = await notificationService.permissionStatus();
      final appInfo = await systemSettings.androidInfo();
      final registered = await notificationService.pendingCount();
      final counts = await instanceDao.countByNotificationStatus();
      final open = await instanceDao.countOpen();
      final future = await instanceDao.countOpenFuture();
      final nextAt = await instanceDao.nextOpenReminderAt();
      final failures = await instanceDao.findNotificationFailures(limit: 10);

      return NotificationHealth(
        permission: permission,
        timezone: timezoneService.name,
        serviceInitialized: notificationService.isInitialized,
        openTasks: open,
        futureTasks: future,
        registered: registered,
        androidSdkInt: appInfo?.sdkInt,
        androidLabel: appInfo?.label,
        failed: counts[NotificationStatus.failed] ?? 0,
        deferred: counts[NotificationStatus.deferred] ?? 0,
        expired: counts[NotificationStatus.expired] ?? 0,
        waiting: NotificationHealth.waitingOf(
          futureTasks: future,
          registered: registered,
        ),
        ignoringBatteryOptimizations: await systemSettings
            .isIgnoringBatteryOptimizations(),
        backgroundRestricted: await systemSettings.isBackgroundRestricted(),
        lastReconcileAt: reconcile.lastReconcileAt,
        lastReconcileSummary: reconcile.lastSummaryText,
        nextReminderAt: nextAt,
        failures: failures,
      );
    });

/// 下一次提醒的可读描述。
/// 下一次提醒的展示文本；`null` 表示没有计划提醒。
///
/// 这里只负责格式化时间，**空态文案由界面层按语言决定**（R09），
/// 避免 provider（无 `BuildContext`）硬编码中文。
String? describeNextReminder(DateTime? value) {
  if (value == null) return null;
  return DateTimeUtils.formatDateTime(value.toLocal());
}
