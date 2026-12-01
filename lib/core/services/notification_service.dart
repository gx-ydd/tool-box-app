import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../exceptions/app_exception.dart';
import '../utils/date_time_utils.dart';
import '../utils/logger_utils.dart';
import '../utils/platform_utils.dart';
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
  });

  final bool granted;

  /// Android 精确闹钟权限；iOS 恒为 `true`。
  final bool exactAlarmAllowed;

  /// 当前平台是否支持本地通知（Web/桌面端为 `false`）。
  final bool platformSupported;

  static const NotificationPermissionStatus unsupported =
      NotificationPermissionStatus(
        granted: false,
        exactAlarmAllowed: false,
        platformSupported: false,
      );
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
  }) : _timezoneService = timezoneService,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final TimezoneService _timezoneService;
  final FlutterLocalNotificationsPlugin _plugin;

  static const String channelId = 'ops_task_reminder';
  static const String channelName = '运维任务提醒';
  static const String channelDescription = '运维任务的定时与周期提醒通知';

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
              '已处理',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              actionSnooze,
              '稍后提醒',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              actionOpen,
              '查看任务',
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
      throw const AppException(AppErrorType.unknown, '通知服务初始化失败，提醒功能可能无法正常工作');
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
        final enabled = await android?.areNotificationsEnabled() ?? false;
        final exact = await android?.canScheduleExactNotifications() ?? false;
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
    } on Object catch (error) {
      LoggerUtils.w('查询通知权限失败：$error');
      return const NotificationPermissionStatus(
        granted: false,
        exactAlarmAllowed: false,
        platformSupported: true,
      );
    }
  }

  /// 申请 Android 精确闹钟权限（跳转系统设置页）。
  Future<void> requestExactAlarmPermission() async {
    if (!PlatformUtils.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.requestExactAlarmsPermission();
  }

  /// 注册一条提醒通知。
  ///
  /// [when] 为 UTC 时间；调度失败时抛出 [AppException]。
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    required String instanceId,
  }) async {
    if (!PlatformUtils.isMobile) return;

    final tzTime = tz.TZDateTime.from(when.toUtc(), _timezoneService.location);
    if (!tzTime.isAfter(tz.TZDateTime.now(_timezoneService.location))) {
      throw const AppException(AppErrorType.validation, '提醒时间已过，无法注册通知');
    }

    final exactAllowed = await _canScheduleExact();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        styleInformation: BigTextStyleInformation(body),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionComplete,
            '已处理',
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            actionSnooze,
            '稍后提醒',
            showsUserInterface: true,
            cancelNotification: false,
          ),
          AndroidNotificationAction(
            actionOpen,
            '查看任务',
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
    } catch (error, stackTrace) {
      LoggerUtils.e('注册通知失败 #$id', error: error, stackTrace: stackTrace);
      throw AppException(
        AppErrorType.unknown,
        '提醒注册失败，请检查通知权限',
        detail: error.toString(),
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

  Future<bool> _canScheduleExact() async {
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
