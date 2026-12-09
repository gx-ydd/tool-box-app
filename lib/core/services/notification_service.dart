import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../constants/app_constants.dart';
import '../exceptions/app_exception.dart';
import '../localization/app_error_messages.dart';
import '../localization/app_l10n.dart';
import '../utils/date_time_utils.dart';
import '../utils/logger_utils.dart';
import '../utils/platform_utils.dart';
import 'system_settings_service.dart';
import 'timezone_service.dart';

/// 用户点击通知（或通知按钮）后产生的操作。
class NotificationTap {
  const NotificationTap({required this.instanceId, required this.actionId});

  /// 执行记录 ID（通知 payload）。
  final String instanceId;

  /// 操作按钮 ID；直接点击通知主体时为 [NotificationService.actionOpen]。
  final String actionId;

  bool get isComplete => actionId == NotificationService.actionComplete;

  bool get isSnooze => actionId == NotificationService.actionSnooze;

  bool get isOpen => actionId == NotificationService.actionOpen;
}

/// 当前已注册的通知摘要，用于同步修复。
class ScheduledNotificationInfo {
  const ScheduledNotificationInfo({required this.id, this.payload});

  final int id;

  /// 通知携带的业务 payload（执行记录 ID）。
  final String? payload;
}

/// 通知权限状态。
class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    required this.granted,
    required this.exactAlarmAllowed,
    required this.platformSupported,
    this.checkFailed = false,
  });

  final bool granted;

  /// Android 精确闹钟权限；iOS 恒为 `true`。
  final bool exactAlarmAllowed;

  /// 当前平台是否支持本地通知（Web/桌面端为 `false`）。
  final bool platformSupported;

  /// 权限查询本身失败（插件不可用/系统接口异常）。
  ///
  /// 为 `true` 时界面应显示「检查失败」并提供重试，而不是断言"未授权"。
  final bool checkFailed;

  static const NotificationPermissionStatus unsupported =
      NotificationPermissionStatus(
        granted: false,
        exactAlarmAllowed: false,
        platformSupported: false,
      );
}

/// 精确闹钟权限申请结果。
enum ExactAlarmRequestOutcome {
  /// 之前就已授权，未打开系统页面。
  alreadyGranted,

  /// 本次授权成功。
  granted,

  /// 已尝试打开系统授权页（用户可能尚未开启就返回）。
  openedSettings,

  /// 当前系统（Android 12 以下）无需该权限。
  unsupported,

  /// 用户返回应用后权限仍未开启。
  notGranted,

  /// 插件与原生入口都不可用。
  failed,
}

class ExactAlarmRequestResult {
  const ExactAlarmRequestResult({
    required this.outcome,
    required this.granted,
    required this.message,
    this.errorDetail,
  });

  final ExactAlarmRequestOutcome outcome;

  /// 操作结束后的真实授权状态（重新查询得到，可信）。
  final bool granted;

  /// 可直接展示给用户的提示。
  final String message;

  /// 仅用于日志的异常信息。
  final String? errorDetail;

  bool get isSuccess =>
      outcome == ExactAlarmRequestOutcome.granted ||
      outcome == ExactAlarmRequestOutcome.alreadyGranted;
}

/// 系统本地通知服务。
///
/// 设计说明：
/// - 不使用 `matchDateTimeComponents` 注册无限重复通知，而是由业务层滚动调度每一条执行记录；
/// - 通知按钮统一设置为"打开界面"（Android `showsUserInterface = true`、iOS `foreground`），
///   由 App 在前台完成数据库写入，保证操作幂等且不依赖后台 isolate 的插件注册；
/// - 通知调度失败时抛出 [AppException]，由业务层记录失败状态并提示用户。
class NotificationService {
  NotificationService({
    required TimezoneService timezoneService,
    FlutterLocalNotificationsPlugin? plugin,
    SystemSettingsService systemSettings = const SystemSettingsService(),
  }) : _timezoneService = timezoneService,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _systemSettings = systemSettings;

  final TimezoneService _timezoneService;
  final FlutterLocalNotificationsPlugin _plugin;
  final SystemSettingsService _systemSettings;

  static const String channelId = 'ops_task_reminder';

  /// 渠道名称/描述走本地化资源。
  ///
  /// 注意：Android 渠道一旦创建，名称与描述**不会**随后续版本修改而更新
  /// （这是系统行为），但 [channelId] 保持不变，因此升级不会丢失用户已有的
  /// 渠道设置（重要性、声音等）。
  String get channelName => AppL10n.strings.notifChannelName;

  String get channelDescription => AppL10n.strings.notifChannelDescription;

  static const String categoryId = 'ops_task_actions';
  static const String actionOpen = 'open';
  static const String actionComplete = 'complete';
  static const String actionSnooze = 'snooze';

  final StreamController<NotificationTap> _tapController =
      StreamController<NotificationTap>.broadcast();

  NotificationTap? _launchTap;
  bool _initialized = false;

  /// 通知点击事件流，供全局导航监听。
  Stream<NotificationTap> get taps => _tapController.stream;

  /// 是否已完成插件初始化（健康检查页展示用）。
  bool get isInitialized => _initialized;

  /// 冷启动时由通知拉起的待处理事件，读取一次后清空。
  NotificationTap? consumeLaunchTap() {
    final tap = _launchTap;
    _launchTap = null;
    return tap;
  }

  Future<void> initialize() async {
    if (_initialized || !PlatformUtils.isMobile) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    final l10n = AppL10n.strings;
    // DarwinNotificationAction 使用 factory 构造，无法作为 const 表达式。
    final darwinSettings = DarwinInitializationSettings(
      // 权限由引导页/设置页显式申请，避免启动即弹窗。
      requestAlertPermission: false,
      requestSoundPermission: false,
      requestBadgePermission: false,
      notificationCategories: <DarwinNotificationCategory>[
        DarwinNotificationCategory(
          categoryId,
          actions: <DarwinNotificationAction>[
            DarwinNotificationAction.plain(
              actionComplete,
              l10n.notifActionComplete,
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              actionSnooze,
              l10n.notifActionSnooze,
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              actionOpen,
              l10n.notifActionOpen,
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
          ],
        ),
      ],
    );

    try {
      await _plugin.initialize(
        settings: InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
        ),
        onDidReceiveNotificationResponse: _handleResponse,
        // 所有按钮都会打开界面，后台回调仅作为兜底，不在此执行业务写库。
        onDidReceiveBackgroundNotificationResponse: _backgroundResponseHandler,
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if ((launchDetails?.didNotificationLaunchApp ?? false) &&
          launchDetails?.notificationResponse != null) {
        _launchTap = _toTap(launchDetails!.notificationResponse!);
      }
      _initialized = true;
      LoggerUtils.i('本地通知服务初始化完成');
    } catch (error, stackTrace) {
      LoggerUtils.e('本地通知初始化失败', error: error, stackTrace: stackTrace);
      throw AppException(
        AppErrorType.unknown,
        AppL10n.strings.notifInitFailed,
        code: AppErrorMessages.notificationInitFailed,
      );
    }
  }

  /// 申请通知权限。返回是否已获得授权。
  Future<bool> requestPermission() async {
    if (!PlatformUtils.isMobile) return false;
    try {
      if (PlatformUtils.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? false;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    } catch (error, stackTrace) {
      LoggerUtils.e('申请通知权限失败', error: error, stackTrace: stackTrace);
      return false;
    }
  }

  /// 查询当前权限状态。
  Future<NotificationPermissionStatus> permissionStatus() async {
    if (!PlatformUtils.isMobile) {
      return NotificationPermissionStatus.unsupported;
    }
    try {
      if (PlatformUtils.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android == null) {
          LoggerUtils.e('查询通知权限失败：Android 插件实例为空');
          return const NotificationPermissionStatus(
            granted: false,
            exactAlarmAllowed: false,
            platformSupported: true,
            checkFailed: true,
          );
        }
        final enabled = await android.areNotificationsEnabled() ?? false;
        final exact = await android.canScheduleExactNotifications() ?? false;
        return NotificationPermissionStatus(
          granted: enabled,
          exactAlarmAllowed: exact,
          platformSupported: true,
        );
      }
      // iOS 不提供同步查询接口，以是否仍有待调度通知/首次申请结果为准，
      // 这里通过再次申请（已授权时系统不会重复弹窗）获取真实状态。
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final check = await ios?.checkPermissions();
      return NotificationPermissionStatus(
        granted: check?.isEnabled ?? false,
        exactAlarmAllowed: true,
        platformSupported: true,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('查询通知权限失败', error: error, stackTrace: stackTrace);
      return const NotificationPermissionStatus(
        granted: false,
        exactAlarmAllowed: false,
        platformSupported: true,
        checkFailed: true,
      );
    }
  }

  /// 申请 Android 精确闹钟权限。
  ///
  /// 流程：
  /// 1. Android 12 以下直接返回「无需授权」；
  /// 2. 已授权直接返回，不重复跳转；
  /// 3. 调用插件接口，它会打开系统特殊访问授权页并等待返回；
  /// 4. 插件实例为空或抛异常时，改用原生通道直接打开授权页（多入口降级）；
  /// 5. 无论哪条路径，最后都**重新查询真实权限状态**，不用方法返回值推断。
  ///
  /// 该方法保证一定返回可展示的结果，不允许静默失败。
  Future<ExactAlarmRequestResult> requestExactAlarmPermission() async {
    final l10n = AppL10n.strings;
    if (!PlatformUtils.isAndroid) {
      return ExactAlarmRequestResult(
        outcome: ExactAlarmRequestOutcome.unsupported,
        granted: false,
        message: l10n.notifExactAlarmNoNeedPlatform,
      );
    }

    final appInfo = await _systemSettings.androidInfo();
    LoggerUtils.d(
      '申请精确闹钟权限：${appInfo?.label ?? 'Android 信息不可用'}，'
      '点击时状态=${await canScheduleExactNotifications()}',
    );

    if (appInfo != null && !appInfo.needsExactAlarmPermission) {
      return ExactAlarmRequestResult(
        outcome: ExactAlarmRequestOutcome.unsupported,
        granted: true,
        message: l10n.notifExactAlarmNoNeedSdk,
      );
    }

    if (await canScheduleExactNotifications()) {
      return ExactAlarmRequestResult(
        outcome: ExactAlarmRequestOutcome.alreadyGranted,
        granted: true,
        message: l10n.notifExactAlarmAlreadyOn,
      );
    }

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) {
      LoggerUtils.e('精确闹钟申请失败：Android 插件实例为空，尝试原生通道降级');
      return _openExactAlarmSettingsFallback(reason: 'Android 插件实例为空');
    }

    try {
      LoggerUtils.i('调用插件 requestExactAlarmsPermission()');
      await android.requestExactAlarmsPermission();
    } on PlatformException catch (error, stackTrace) {
      LoggerUtils.e(
        '插件申请精确闹钟权限异常：${error.code} ${error.message}',
        error: error,
        stackTrace: stackTrace,
      );
      return _openExactAlarmSettingsFallback(
        reason: '插件异常：${error.code}',
        detail: error.message,
      );
    } on MissingPluginException catch (error, stackTrace) {
      LoggerUtils.e('插件未实现精确闹钟申请', error: error, stackTrace: stackTrace);
      return _openExactAlarmSettingsFallback(reason: '插件未实现精确闹钟申请');
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('申请精确闹钟权限未知异常', error: error, stackTrace: stackTrace);
      return _openExactAlarmSettingsFallback(
        reason: '未知异常',
        detail: error.toString(),
      );
    }

    // 关键：不以插件返回值判断，返回应用后重新查询系统真实状态。
    final granted = await canScheduleExactNotifications();
    LoggerUtils.i('精确闹钟授权返回，当前状态=$granted');

    if (granted) {
      return ExactAlarmRequestResult(
        outcome: ExactAlarmRequestOutcome.granted,
        granted: true,
        message: l10n.notifExactAlarmJustOn,
      );
    }
    return ExactAlarmRequestResult(
      outcome: ExactAlarmRequestOutcome.notGranted,
      granted: false,
      message: l10n.notifExactAlarmStillOff,
    );
  }

  /// 插件不可用时的原生兜底：直接打开系统授权页。
  Future<ExactAlarmRequestResult> _openExactAlarmSettingsFallback({
    required String reason,
    String? detail,
  }) async {
    final l10n = AppL10n.strings;
    final outcome = await _systemSettings.openExactAlarmSettings();
    switch (outcome) {
      case ExactAlarmSettingsOutcome.opened:
        return ExactAlarmRequestResult(
          outcome: ExactAlarmRequestOutcome.openedSettings,
          granted: false,
          message: l10n.notifExactAlarmOpenedSettings,
          errorDetail: '$reason${detail == null ? '' : '：$detail'}',
        );
      case ExactAlarmSettingsOutcome.alreadyGranted:
        return ExactAlarmRequestResult(
          outcome: ExactAlarmRequestOutcome.alreadyGranted,
          granted: true,
          message: l10n.notifExactAlarmAlreadyOn,
        );
      case ExactAlarmSettingsOutcome.unsupported:
        return ExactAlarmRequestResult(
          outcome: ExactAlarmRequestOutcome.unsupported,
          granted: true,
          message: l10n.notifExactAlarmNoNeedSdk,
        );
      case ExactAlarmSettingsOutcome.appDetails:
        return ExactAlarmRequestResult(
          outcome: ExactAlarmRequestOutcome.openedSettings,
          granted: false,
          message: l10n.notifExactAlarmAppDetails,
          errorDetail: reason,
        );
      case ExactAlarmSettingsOutcome.unavailable:
        return ExactAlarmRequestResult(
          outcome: ExactAlarmRequestOutcome.failed,
          granted: false,
          message: l10n.notifExactAlarmUnavailable,
          errorDetail: '$reason${detail == null ? '' : '：$detail'}',
        );
    }
  }

  /// 注册一条提醒通知。
  ///
  /// [when] 为 UTC 时间；调度失败时抛出 [AppException]。
  /// 返回 `true` 表示使用了精确闹钟，`false` 表示系统降级为非精确投递。
  Future<bool> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    required String instanceId,
  }) async {
    if (!PlatformUtils.isMobile) return true;

    final tzTime = tz.TZDateTime.from(when.toUtc(), _timezoneService.location);
    if (!tzTime.isAfter(tz.TZDateTime.now(_timezoneService.location))) {
      throw AppException(
        AppErrorType.validation,
        AppL10n.strings.notifTimePassed,
      );
    }

    final exactAllowed = await canScheduleExactNotifications();
    final l10n = AppL10n.strings;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(body),
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionComplete,
            l10n.notifActionComplete,
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            actionSnooze,
            l10n.notifActionSnooze,
            showsUserInterface: true,
            cancelNotification: false,
          ),
          AndroidNotificationAction(
            actionOpen,
            l10n.notifActionOpen,
            showsUserInterface: true,
            cancelNotification: false,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        categoryIdentifier: categoryId,
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
        presentList: true,
      ),
    );

    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tzTime,
        notificationDetails: details,
        androidScheduleMode: exactAllowed
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: instanceId,
      );
      LoggerUtils.d(
        '已注册通知 #$id -> ${DateTimeUtils.formatDateTime(when)}'
        '（精确: $exactAllowed）',
      );
      return exactAllowed;
    } catch (error, stackTrace) {
      LoggerUtils.e('注册通知失败 #$id', error: error, stackTrace: stackTrace);
      throw AppException(
        AppErrorType.unknown,
        AppL10n.strings.notifScheduleFailed,
        detail: error.toString(),
        code: AppErrorMessages.notificationScheduleFailed,
      );
    }
  }

  Future<void> cancel(int id) async {
    if (!PlatformUtils.isMobile) return;
    try {
      await _plugin.cancel(id: id);
    } catch (error) {
      LoggerUtils.w('取消通知失败 #$id：$error');
    }
  }

  Future<void> cancelAll() async {
    if (!PlatformUtils.isMobile) return;
    try {
      await _plugin.cancelAll();
    } catch (error) {
      LoggerUtils.w('取消全部通知失败：$error');
    }
  }

  Future<int> pendingCount() async {
    if (!PlatformUtils.isMobile) return 0;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending.length;
    } catch (_) {
      return 0;
    }
  }

  /// 读取系统当前已注册的通知，用于修复调度状态。
  Future<List<ScheduledNotificationInfo>> pendingNotifications() async {
    if (!PlatformUtils.isMobile) return const <ScheduledNotificationInfo>[];
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return pending
          .map(
            (item) =>
                ScheduledNotificationInfo(id: item.id, payload: item.payload),
          )
          .toList(growable: false);
    } catch (error) {
      LoggerUtils.w('读取待调度通知失败：$error');
      return const <ScheduledNotificationInfo>[];
    }
  }

  /// 当前是否允许精确闹钟（Android 12+ 需要用户授权；iOS 恒为可用）。
  Future<bool> canScheduleExactNotifications() async {
    if (!PlatformUtils.isAndroid) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 发送一条立即展示的测试通知。
  ///
  /// 用于健康检查页验证通知渠道、权限与系统展示链路是否可用。
  Future<void> showTestNotification() async {
    if (!PlatformUtils.isMobile) {
      throw AppException(
        AppErrorType.validation,
        AppL10n.strings.notifPermissionPlatformUnsupported,
      );
    }
    try {
      final l10n = AppL10n.strings;
      await _plugin.show(
        id: AppConstants.testNotificationId,
        title: l10n.notifTestTitle,
        body: l10n.notifTestBody,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(l10n.notifTestBody),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentSound: true,
            presentList: true,
          ),
        ),
      );
    } catch (error, stackTrace) {
      LoggerUtils.e('发送测试通知失败', error: error, stackTrace: stackTrace);
      throw AppException(AppErrorType.unknown, AppL10n.strings.notifTestFailed);
    }
  }

  /// 逾期汇总补提醒。
  ///
  /// 启动时若发现多条提醒已错过，只发一条汇总通知，
  /// 避免一次弹出大量历史提醒；固定 ID 保证同一时间只有一条。
  Future<void> showOverdueSummary({required int count}) async {
    if (!PlatformUtils.isMobile || count <= 0) return;
    try {
      final l10n = AppL10n.strings;
      await _plugin.show(
        id: AppConstants.overdueSummaryNotificationId,
        title: l10n.notifOverdueTitle(count),
        body: l10n.notifOverdueBody,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentSound: true,
            presentList: true,
          ),
        ),
      );
      LoggerUtils.i('已发送逾期汇总提醒：$count 条');
    } catch (error) {
      LoggerUtils.w('发送逾期汇总提醒失败：$error');
    }
  }

  void _handleResponse(NotificationResponse response) {
    final tap = _toTap(response);
    if (tap == null) return;
    _tapController.add(tap);
  }

  NotificationTap? _toTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return null;
    return NotificationTap(
      instanceId: payload,
      actionId: response.actionId ?? actionOpen,
    );
  }

  void dispose() {
    _tapController.close();
  }
}

/// 后台通知回调兜底实现。
///
/// 因为所有通知按钮都配置为打开界面（`showsUserInterface = true`），
/// 正常情况下该回调不会触发；这里保持空实现以满足插件注册要求。
@pragma('vm:entry-point')
void _backgroundResponseHandler(NotificationResponse response) {
  // 不在后台 isolate 写数据库，避免插件未注册与并发写冲突。
}
