import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../../../core/utils/platform_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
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
        title: const Text('提醒健康检查'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: healthAsync.when(
        loading: () => const LoadingView(message: '正在检查提醒状态…'),
        error: (error, stackTrace) => ErrorState(
          message: userMessageOf(error, fallback: '检查失败，请稍后重试'),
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
      showAppSnack(context, '申请失败：未获得系统返回结果，请重试或手动前往系统设置开启', isError: true);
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
          title: '权限与系统限制',
          children: <Widget>[
            _InfoRow(
              label: '通知权限',
              value: permission.platformSupported
                  ? (permission.checkFailed
                        ? '检查失败，请重试'
                        : (permission.granted ? '已开启' : '未开启'))
                  : '当前平台不支持本地通知',
              highlight: permission.checkFailed || !permission.granted
                  ? theme.colorScheme.error
                  : null,
            ),
            _InfoRow(
              label: '精确闹钟',
              value: _exactAlarmText(permission),
              highlight:
                  PlatformUtils.isAndroid &&
                      !permission.exactAlarmAllowed &&
                      !permission.checkFailed
                  ? theme.colorScheme.error
                  : null,
            ),
            _InfoRow(
              label: '电池优化',
              value: _batteryText(health.ignoringBatteryOptimizations),
              highlight: health.ignoringBatteryOptimizations == false
                  ? theme.colorScheme.tertiary
                  : null,
            ),
            _InfoRow(
              label: '后台限制',
              value: _backgroundText(health.backgroundRestricted),
              highlight: health.backgroundRestricted == true
                  ? theme.colorScheme.tertiary
                  : null,
            ),
            _InfoRow(label: '设备时区', value: health.timezone),
            if (health.androidLabel != null)
              _InfoRow(label: '系统版本', value: health.androidLabel!),
            _InfoRow(
              label: '通知服务',
              value: health.serviceInitialized ? '已初始化' : '未初始化（提醒不可用）',
              highlight: health.serviceInitialized
                  ? null
                  : theme.colorScheme.error,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Section(
          title: '调度概览',
          children: <Widget>[
            _InfoRow(label: '待提醒任务', value: '${health.openTasks} 条未处理'),
            _InfoRow(
              label: '已注册通知',
              value: '${health.registered} 条（仅代表已注册，不代表已送达）',
            ),
            _InfoRow(label: '等待调度', value: '${health.waiting} 条'),
            _InfoRow(label: '降级提醒', value: '${health.deferred} 条（非精确）'),
            _InfoRow(
              label: '调度失败',
              value: '${health.failed} 条',
              highlight: health.failed > 0 ? theme.colorScheme.error : null,
            ),
            _InfoRow(
              label: '最近同步',
              value: health.lastReconcileAt == null
                  ? '尚未同步'
                  : DateTimeUtils.formatDateTime(
                      health.lastReconcileAt!.toLocal(),
                    ),
            ),
            if (health.lastReconcileSummary != null)
              _InfoRow(label: '同步结果', value: health.lastReconcileSummary!),
            _InfoRow(
              label: '下一次提醒',
              value: describeNextReminder(health.nextReminderAt),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _Section(
          title: '可执行操作',
          children: <Widget>[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                FilledButton.tonal(
                  onPressed: () => _requestPermission(context, ref),
                  child: const Text('申请通知权限'),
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
                    child: const Text('电池优化白名单'),
                  ),
                OutlinedButton(
                  onPressed: () => _openSettings(context, ref),
                  child: const Text('打开通知设置'),
                ),
                OutlinedButton(
                  onPressed: () => _sendTest(context, ref),
                  child: const Text('发送测试通知'),
                ),
                FilledButton(
                  onPressed: () => _repair(context, ref),
                  child: const Text('立即修复通知'),
                ),
                OutlinedButton(
                  onPressed: () => _showFailures(context, health.failures),
                  child: Text('调度异常记录（${health.failures.length}）'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '通知权限与精确闹钟是两回事：前者控制能否发通知，'
              '后者决定提醒能否准点。Android 12 以下不需要精确闹钟授权。',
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
                    '「已注册」只表示通知已交给系统调度，不能证明一定送达。'
                    'Android 强制停止应用、厂商后台清理、关闭通知权限或撤销精确闹钟权限后，'
                    '提醒可能延迟或不送达；iOS 长期不打开 App 时，待调度通知上限为 64 条，'
                    '本应用保留最近 60 条并采用滚动调度。',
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

  String _exactAlarmText(NotificationPermissionStatus permission) {
    if (!PlatformUtils.isAndroid) return 'iOS 使用系统通知，无需该权限';
    if (permission.checkFailed) return '检查失败，请重试';
    final sdk = health.androidSdkInt;
    if (sdk != null && sdk < 31) return '当前系统无需额外授权';
    if (permission.exactAlarmAllowed) return '已授权';
    return '未授权，提醒可能延后';
  }

  String _batteryText(bool? value) {
    if (!PlatformUtils.isAndroid) return '未知（iOS 无对应设置）';
    if (value == null) return '未知（当前机型无法检测）';
    return value ? '已忽略电池优化' : '受电池优化限制，可能延后提醒';
  }

  String _backgroundText(bool? value) {
    if (value == null) return '未知（厂商后台策略无法通过系统接口检测）';
    return value ? '系统限制了后台运行' : '未限制';
  }

  Future<void> _requestPermission(BuildContext context, WidgetRef ref) async {
    final service = ref.read(notificationServiceProvider);
    final granted = await service.requestPermission();
    if (!context.mounted) return;
    ref.invalidate(notificationStatusProvider);
    ref.invalidate(notificationHealthProvider);
    showAppSnack(
      context,
      granted ? '通知权限已开启' : '未获得通知权限，请在系统设置中手动开启',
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
      ok ? '已跳转电池优化设置' : '当前设备不支持自动跳转，请手动在系统设置中允许后台运行',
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
        '无法自动打开设置，请手动进入「系统设置 → 通知 → ${AppStrings.appName}」',
        isError: true,
      );
    }
  }

  Future<void> _sendTest(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(notificationServiceProvider).showTestNotification();
      if (!context.mounted) return;
      showAppSnack(context, '测试通知已发送，若未看到请检查通知权限与免打扰设置');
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
            ? '修复完成，仍有 ${result.failed} 条失败'
            : '通知已校准：${result.summary}',
        isError: result.hasFailure,
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      showAppSnack(
        context,
        userMessageOf(error, fallback: '修复失败，请稍后重试'),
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
      builder: (dialogContext) => AlertDialog(
        title: const Text('调度异常记录'),
        content: SizedBox(
          width: double.maxFinite,
          child: failures.isEmpty
              ? const Text('暂无调度失败记录')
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
                          '提醒 ${DateTimeUtils.formatDateTime(item.reminderAt.toLocal())}'
                          ' · 失败 ${item.notificationRetryCount} 次',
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
            child: const Text(AppStrings.close),
          ),
        ],
      ),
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

    if (sdk != null && sdk < 31) {
      return const OutlinedButton(onPressed: null, child: Text('当前系统无需额外授权'));
    }
    if (permission.checkFailed) {
      return OutlinedButton(
        onPressed: onRetryCheck,
        child: const Text('重试权限检查'),
      );
    }
    if (permission.exactAlarmAllowed) {
      return const OutlinedButton(onPressed: null, child: Text('精确闹钟已授权'));
    }
    return FilledButton.tonal(
      onPressed: requesting ? null : onRequest,
      child: requesting
          ? const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: AppSpacing.sm),
                Text('正在打开系统设置…'),
              ],
            )
          : const Text('申请闹钟授权'),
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
