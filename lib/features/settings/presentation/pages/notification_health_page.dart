import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/l10n_context.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../../../core/utils/platform_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../tasks/data/models/task_instance.dart';
import '../../../tasks/presentation/providers/task_list_providers.dart';
import '../providers/notification_health_provider.dart';

/// 提醒健康检查页。
///
/// 目标：让用户能自己判断"提醒为什么不响"，并提供可执行的修复动作。
/// 所有检测结果都标注来源；无法检测的项显示「未知」，绝不猜测。
class NotificationHealthPage extends ConsumerStatefulWidget {
  const NotificationHealthPage({super.key});

  @override
  ConsumerState<NotificationHealthPage> createState() =>
      _NotificationHealthPageState();
}

class _NotificationHealthPageState extends ConsumerState<NotificationHealthPage>
    with WidgetsBindingObserver {
  /// 正在申请精确闹钟权限，用于禁用按钮、防止重复打开系统页面。
  bool _requestingExact = false;

  /// 请求序号：从系统设置返回时作废旧请求，避免重复提示或卡在 loading。
  int _requestSeq = 0;

  /// 上次已知的精确闹钟授权状态，用于识别「返回后权限由无变有」。
  bool? _lastExactAllowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(_onResumed());
  }

  /// 从系统授权页返回：刷新权限、更新按钮，并在权限刚开启时重新校准通知。
  Future<void> _onResumed() async {
    // 保留进行中的申请序号：用户从系统设置返回时，插件回调通常紧随其后，
    // 让它正常给出结果提示；仅在迟迟没有回调时兜底解除 loading。
    if (_requestingExact) {
      Timer(const Duration(seconds: 2), () {
        if (mounted && _requestingExact) {
          setState(() => _requestingExact = false);
        }
      });
    }
    ref.invalidate(notificationStatusProvider);
    ref.invalidate(notificationHealthProvider);

    if (!PlatformUtils.isAndroid) return;
    final service = ref.read(notificationServiceProvider);
    final allowed = await service.canScheduleExactNotifications();
    final wasAllowed = _lastExactAllowed;
    _lastExactAllowed = allowed;
    LoggerUtils.d('App 恢复前台：精确闹钟=$allowed（上次=$wasAllowed）');

    // 权限由关闭变为开启：把此前降级/失败的通知重新按精确模式注册。
    if (allowed && wasAllowed == false) {
      final result = await ref
          .read(notificationReconcileServiceProvider)
          .reconcile();
      LoggerUtils.i('授权后通知校准：${result.summary}');
      ref.invalidate(notificationHealthProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final healthAsync = ref.watch(notificationHealthProvider);
    final health = healthAsync.value;
    if (health != null) {
      _lastExactAllowed = health.permission.exactAlarmAllowed;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.notifHealthTitle),
        actions: <Widget>[
          IconButton(
            tooltip: context.l10n.notifHealthRefreshTip,
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: healthAsync.when(
        loading: () => LoadingView(message: context.l10n.notifHealthLoading),
        error: (error, stackTrace) => ErrorState(
          message: userMessageOf(
            error,
            fallback: context.l10n.notifHealthLoadFailed,
          ),
          onRetry: _refresh,
        ),
        data: (data) => _HealthBody(
          health: data,
          requestingExact: _requestingExact,
          onRequestExact: _requestExactAlarm,
          onRetryCheck: _refresh,
        ),
      ),
    );
  }

  void _refresh() {
    ref.invalidate(notificationStatusProvider);
    ref.invalidate(notificationHealthProvider);
  }

  /// 申请精确闹钟权限：一定有反馈，且不会因异步异常而无响应。
  Future<void> _requestExactAlarm() async {
    if (_requestingExact) return;
    final seq = ++_requestSeq;
    setState(() => _requestingExact = true);
    LoggerUtils.i('点击「申请闹钟授权」');

    ExactAlarmRequestResult? result;
    try {
      result = await ref
          .read(notificationServiceProvider)
          .requestExactAlarmPermission();
    } on Object catch (error, stackTrace) {
      // 服务层已兜底，这里仅防御遗漏，保证界面一定有提示。
      LoggerUtils.e('申请闹钟授权异常（界面层兜底）', error: error, stackTrace: stackTrace);
    }

    if (!mounted || seq != _requestSeq) return;
    setState(() => _requestingExact = false);
    _refresh();

    if (result == null) {
      showAppSnack(
        context,
        context.l10n.notifHealthRequestNoResult,
        isError: true,
      );
      return;
    }

    if (result.outcome == ExactAlarmRequestOutcome.granted) {
      // 授权成功后立即把降级/失败的通知重新注册为精确通知。
      final summary = await ref
          .read(notificationReconcileServiceProvider)
          .reconcile();
      LoggerUtils.i('授权后通知校准：${summary.summary}');
      if (mounted) ref.invalidate(notificationHealthProvider);
    }

    if (!mounted) return;
    showAppSnack(
      context,
      result.message,
      isError: result.outcome == ExactAlarmRequestOutcome.failed,
    );
  }
}

class _HealthBody extends ConsumerWidget {
  const _HealthBody({
    required this.health,
    required this.requestingExact,
    required this.onRequestExact,
    required this.onRetryCheck,
  });

  final NotificationHealth health;
  final bool requestingExact;
  final Future<void> Function() onRequestExact;
  final VoidCallback onRetryCheck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final permission = health.permission;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        _Section(
          title: l10n.notifSectionPermission,
          children: <Widget>[
            _InfoRow(
              label: l10n.notifPermissionLabel,
              value: permission.platformSupported
                  ? (permission.checkFailed
                        ? l10n.notifPermissionCheckFailed
                        : (permission.granted
                              ? l10n.notifPermissionOn
                              : l10n.notifPermissionOff))
                  : l10n.notifPermissionPlatformUnsupported,
              highlight: permission.checkFailed || !permission.granted
                  ? theme.colorScheme.error
                  : null,
            ),
            _InfoRow(
              label: l10n.notifExactAlarmLabel,
              value: _exactAlarmText(permission, l10n),
              highlight:
                  PlatformUtils.isAndroid &&
                      !permission.exactAlarmAllowed &&
                      !permission.checkFailed
                  ? theme.colorScheme.error
                  : null,
            ),
            _InfoRow(
              label: l10n.notifBatteryLabel,
              value: _batteryText(health.ignoringBatteryOptimizations, l10n),
              highlight: health.ignoringBatteryOptimizations == false
                  ? theme.colorScheme.tertiary
                  : null,
            ),
            _InfoRow(
              label: l10n.notifBackgroundLabel,
              value: _backgroundText(health.backgroundRestricted, l10n),
              highlight: health.backgroundRestricted == true
                  ? theme.colorScheme.tertiary
                  : null,
            ),
            _InfoRow(label: l10n.notifTimezoneLabel, value: health.timezone),
            if (health.androidLabel != null)
              _InfoRow(
                label: l10n.notifSystemVersionLabel,
                value: health.androidLabel!,
              ),
            _InfoRow(
              label: l10n.notifServiceLabel,
              value: health.serviceInitialized
                  ? l10n.notifServiceReady
                  : l10n.notifServiceNotReady,
              highlight: health.serviceInitialized
                  ? null
                  : theme.colorScheme.error,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Section(
          title: l10n.notifSectionSchedule,
          children: <Widget>[
            _InfoRow(
              label: l10n.notifOpenTasksLabel,
              value: l10n.notifOpenTasksCount(health.openTasks),
            ),
            _InfoRow(
              label: l10n.notifRegisteredLabel,
              value: l10n.notifRegisteredCount(health.registered),
            ),
            _InfoRow(
              label: l10n.notifWaitingLabel,
              value: l10n.notifCountPlain(health.waiting),
            ),
            _InfoRow(
              label: l10n.notifDeferredLabel,
              value: l10n.notifDeferredCount(health.deferred),
            ),
            _InfoRow(
              label: l10n.notifFailedLabel,
              value: l10n.notifCountPlain(health.failed),
              highlight: health.failed > 0 ? theme.colorScheme.error : null,
            ),
            _InfoRow(
              label: l10n.notifLastSyncLabel,
              value: health.lastReconcileAt == null
                  ? l10n.notifNeverSynced
                  : DateTimeUtils.formatDateTime(
                      health.lastReconcileAt!.toLocal(),
                    ),
            ),
            if (health.lastReconcileSummary != null)
              _InfoRow(
                label: l10n.notifSyncResultLabel,
                value: health.lastReconcileSummary!,
              ),
            _InfoRow(
              label: l10n.notifNextReminderLabel,
              value:
                  describeNextReminder(health.nextReminderAt) ??
                  l10n.notifNoNextReminder,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Section(
          title: l10n.notifSectionActions,
          children: <Widget>[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                FilledButton.tonal(
                  onPressed: () => _requestPermission(context, ref),
                  child: Text(l10n.notifRequestPermission),
                ),
                if (PlatformUtils.isAndroid)
                  _ExactAlarmAction(
                    health: health,
                    requesting: requestingExact,
                    onRequest: onRequestExact,
                    onRetryCheck: onRetryCheck,
                  ),
                if (PlatformUtils.isAndroid)
                  OutlinedButton(
                    onPressed: () => _requestBattery(context, ref),
                    child: Text(l10n.notifBatteryWhitelist),
                  ),
                OutlinedButton(
                  onPressed: () => _openSettings(context, ref),
                  child: Text(l10n.notifOpenSettings),
                ),
                OutlinedButton(
                  onPressed: () => _sendTest(context, ref),
                  child: Text(l10n.notifSendTest),
                ),
                FilledButton(
                  onPressed: () => _repair(context, ref),
                  child: Text(l10n.notifRepairNow),
                ),
                OutlinedButton(
                  onPressed: () => _showFailures(context, health.failures),
                  child: Text(
                    l10n.notifFailureLogCount(health.failures.length),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.notifPermissionVsExactHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.notifRegisteredDisclaimer,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _exactAlarmText(
    NotificationPermissionStatus permission,
    AppLocalizations l10n,
  ) {
    if (!PlatformUtils.isAndroid) return l10n.notifExactAlarmIos;
    if (permission.checkFailed) return l10n.notifPermissionCheckFailed;
    final sdk = health.androidSdkInt;
    if (sdk != null && sdk < 31) return l10n.notifExactAlarmSdkOld;
    if (permission.exactAlarmAllowed) return l10n.notifExactAlarmGranted;
    return l10n.notifExactAlarmNotGranted;
  }

  String _batteryText(bool? value, AppLocalizations l10n) {
    if (!PlatformUtils.isAndroid) return l10n.notifBatteryIosUnknown;
    if (value == null) return l10n.notifBatteryUnknown;
    return value ? l10n.notifBatteryIgnored : l10n.notifBatteryRestricted;
  }

  String _backgroundText(bool? value, AppLocalizations l10n) {
    if (value == null) return l10n.notifBackgroundUnknown;
    return value
        ? l10n.notifBackgroundRestricted
        : l10n.notifBackgroundUnrestricted;
  }

  Future<void> _requestPermission(BuildContext context, WidgetRef ref) async {
    final service = ref.read(notificationServiceProvider);
    final granted = await service.requestPermission();
    if (!context.mounted) return;
    ref.invalidate(notificationStatusProvider);
    ref.invalidate(notificationHealthProvider);
    showAppSnack(
      context,
      granted
          ? context.l10n.notifPermissionGrantedToast
          : context.l10n.notifPermissionDeniedToast,
      isError: !granted,
    );
  }

  Future<void> _requestBattery(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(systemSettingsServiceProvider)
        .requestIgnoreBatteryOptimizations();
    if (!context.mounted) return;
    ref.invalidate(notificationHealthProvider);
    showAppSnack(
      context,
      ok
          ? context.l10n.notifBatterySettingsOpenedToast
          : context.l10n.notifBatterySettingsManualToast,
      isError: !ok,
    );
  }

  Future<void> _openSettings(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(systemSettingsServiceProvider)
        .openNotificationSettings();
    if (!context.mounted) return;
    if (!ok) {
      showAppSnack(
        context,
        context.l10n.notifOpenSettingsFailed(context.l10n.appName),
        isError: true,
      );
    }
  }

  Future<void> _sendTest(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(notificationServiceProvider).showTestNotification();
      if (!context.mounted) return;
      showAppSnack(context, context.l10n.notifTestSentToast);
    } on AppException catch (error) {
      if (!context.mounted) return;
      showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _repair(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref
          .read(notificationReconcileServiceProvider)
          .reconcile();
      if (!context.mounted) return;
      ref.invalidate(notificationHealthProvider);
      ref.invalidate(pendingTasksProvider);
      showAppSnack(
        context,
        result.hasFailure
            ? context.l10n.notifRepairPartial(result.failed)
            : context.l10n.notifRepaired(result.summary),
        isError: result.hasFailure,
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      showAppSnack(
        context,
        userMessageOf(error, fallback: context.l10n.notifRepairFailed),
        isError: true,
      );
    }
  }

  Future<void> _showFailures(
    BuildContext context,
    List<TaskInstance> failures,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final l10n = dialogContext.l10n;
        return AlertDialog(
          title: Text(l10n.notifFailureLogTitle),
          content: SizedBox(
            width: double.maxFinite,
            child: failures.isEmpty
                ? Text(l10n.notifNoFailures)
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: failures.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final item = failures[index];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.titleSnapshot,
                            style: Theme.of(dialogContext).textTheme.bodyMedium,
                          ),
                          Text(
                            l10n.notifFailureLine(
                              DateTimeUtils.formatDateTime(
                                item.reminderAt.toLocal(),
                              ),
                              item.notificationRetryCount,
                            ),
                            style: Theme.of(dialogContext).textTheme.bodySmall,
                          ),
                          if (item.notificationError != null)
                            Text(
                              item.notificationError!,
                              style: Theme.of(dialogContext).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      dialogContext,
                                    ).colorScheme.error,
                                  ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: AppTheme.horizontalButtonStyle(),
              child: Text(l10n.commonClose),
            ),
          ],
        );
      },
    );
  }
}

/// 精确闹钟操作按钮：根据系统版本与授权状态展示不同内容。
class _ExactAlarmAction extends StatelessWidget {
  const _ExactAlarmAction({
    required this.health,
    required this.requesting,
    required this.onRequest,
    required this.onRetryCheck,
  });

  final NotificationHealth health;
  final bool requesting;
  final Future<void> Function() onRequest;
  final VoidCallback onRetryCheck;

  @override
  Widget build(BuildContext context) {
    final permission = health.permission;
    final sdk = health.androidSdkInt;

    final l10n = context.l10n;
    if (sdk != null && sdk < 31) {
      return OutlinedButton(
        onPressed: null,
        child: Text(l10n.notifExactAlarmSdkOld),
      );
    }
    if (permission.checkFailed) {
      return OutlinedButton(
        onPressed: onRetryCheck,
        child: Text(l10n.notifRetryPermissionCheck),
      );
    }
    if (permission.exactAlarmAllowed) {
      return OutlinedButton(
        onPressed: null,
        child: Text(l10n.notifExactAlarmGrantedButton),
      );
    }
    return FilledButton.tonal(
      onPressed: requesting ? null : onRequest,
      child: requesting
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(l10n.notifOpeningSettings),
              ],
            )
          : Text(l10n.notifRequestAlarmPermission),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.sm),
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.highlight});

  final String label;
  final String value;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(color: highlight),
            ),
          ),
        ],
      ),
    );
  }
}
