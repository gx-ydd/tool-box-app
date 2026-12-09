// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'ToolBox';

  @override
  String get appSlogan => 'Order in work, method in life.';

  @override
  String get appDescription =>
      'ToolBox is a local-first personal utility suite that brings task management, a knowledge base, IT asset tracking, security verification and developer/network tools together in one app.';

  @override
  String get appVersionName => 'V3.4.1 Security hardening and i18n completion';

  @override
  String get commonOk => 'OK';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonReset => 'Reset';

  @override
  String get commonClose => 'Close';

  @override
  String get commonDone => 'Done';

  @override
  String get commonMore => 'More';

  @override
  String get commonDetail => 'View details';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonCopy => 'Copy';

  @override
  String get commonCopied => 'Copied to clipboard';

  @override
  String get commonSearch => 'Search';

  @override
  String get commonBack => 'Back';

  @override
  String get commonAdd => 'Add';

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonLoading => 'Loading…';

  @override
  String get commonLoadFailed => 'Failed to load, please try again later';

  @override
  String get commonOperationFailed =>
      'Operation failed, please try again later';

  @override
  String get commonRetryLater => 'Please try again later';

  @override
  String get commonNoMoreData => 'No more items';

  @override
  String get commonLoadMoreFailed =>
      'Failed to load more, pull down to refresh';

  @override
  String get commonPullToRefresh => 'Pull down to refresh';

  @override
  String get commonProcessing => 'Processing…';

  @override
  String get commonUnknown => 'Unknown';

  @override
  String get commonNotSet => 'Not set';

  @override
  String get commonNone => 'None';

  @override
  String get commonEnabled => 'Enabled';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get commonGranted => 'Granted';

  @override
  String get commonNotGranted => 'Not granted';

  @override
  String get commonApply => 'Request';

  @override
  String get commonGoToSettings => 'Go to settings';

  @override
  String commonRecords(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records',
      one: '1 record',
      zero: 'No records',
    );
    return '$_temp0';
  }

  @override
  String commonItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'No items',
    );
    return '$_temp0';
  }

  @override
  String commonDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
      zero: '0 days',
    );
    return '$_temp0';
  }

  @override
  String commonItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: '0 items',
    );
    return '$_temp0';
  }

  @override
  String get navTasks => 'Tasks';

  @override
  String get navWorkspace => 'Workspace';

  @override
  String get navKnowledge => 'Knowledge';

  @override
  String get tabAllTasks => 'All tasks';

  @override
  String get tabAssistant => 'AI Assistant';

  @override
  String get errorNetworkTimeout => 'Network request timed out';

  @override
  String get errorPermissionDenied => 'Permission not granted';

  @override
  String get errorDataNotFound => 'Record not found';

  @override
  String get errorInvalidInput => 'Invalid input';

  @override
  String get errorBackupFailed => 'Backup failed';

  @override
  String get errorRestoreFailed => 'Restore failed';

  @override
  String get errorAuthenticationFailed => 'Authentication failed';

  @override
  String get errorUnknown => 'Something went wrong';

  @override
  String get errorBootstrapFailed => 'Failed to initialize the app';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsThemeMode => 'Theme';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsNotifications => 'Notifications and permissions';

  @override
  String get settingsNotificationPermission => 'Notification permission';

  @override
  String get settingsNotificationChecking => 'Checking…';

  @override
  String get settingsNotificationUnsupported =>
      'Local notifications are not supported on this platform';

  @override
  String get settingsNotificationGrantedTip =>
      'Notification permission granted';

  @override
  String get settingsNotificationDeniedTip =>
      'Notification permission not granted, please enable it in system settings';

  @override
  String get settingsNotificationHealth => 'Reminder health check';

  @override
  String get settingsNotificationHealthSubtitle =>
      'Permissions, exact alarms, scheduled count and anomalies';

  @override
  String get settingsExactAlarm => 'Exact alarms';

  @override
  String get settingsExactAlarmAllowed => 'Exact reminders allowed';

  @override
  String get settingsExactAlarmDenied =>
      'Exact alarm permission is off, reminders may be delayed';

  @override
  String get settingsTaskCategories => 'Task categories';

  @override
  String get settingsTaskCategoriesSubtitle =>
      'Manage categories, icons and default reminder policies';

  @override
  String get settingsAssets => 'IT assets';

  @override
  String get settingsAssetsSubtitle =>
      'Scan assets, track expiry dates and renewal reminders';

  @override
  String get settingsAiService => 'AI service';

  @override
  String get settingsSecurityBackup => 'Security and backup';

  @override
  String get settingsMfa => 'Virtual MFA authenticator';

  @override
  String get settingsMfaSubtitle =>
      'Standard TOTP codes, secrets kept in system secure storage';

  @override
  String get settingsMfaBackup => 'Authenticator encrypted backup';

  @override
  String get settingsMfaBackupSubtitle =>
      'Separate encrypted file, not included in regular backups';

  @override
  String get settingsDataBackup => 'Data backup and restore';

  @override
  String get settingsDataBackupSubtitle =>
      'Tasks, assets, knowledge base, chats and tool preferences';

  @override
  String get settingsWorkspaceKnowledge => 'Workspace and knowledge base';

  @override
  String get settingsWorkspaceOverview => 'Show operations overview';

  @override
  String get settingsWorkspaceOverviewSubtitle =>
      'Today\'s tasks, overdue items and asset expiry';

  @override
  String get settingsWorkspaceFavorites => 'Show frequently used tools';

  @override
  String get settingsWorkspaceRecent => 'Show recently used';

  @override
  String get settingsAiFloating => 'Enable global AI floating entry';

  @override
  String get settingsAiFloatingSubtitle =>
      'Hidden automatically on sensitive pages';

  @override
  String get settingsKnowledgeVersionRetention => 'Knowledge versions kept';

  @override
  String settingsKnowledgeVersionRetentionSubtitle(int count) {
    return 'Keep the $count most recent published versions';
  }

  @override
  String get settingsKnowledgeFullTextSearch => 'Knowledge full-text search';

  @override
  String get settingsDataStats => 'Data statistics';

  @override
  String get settingsStatTotalTasks => 'Total records';

  @override
  String get settingsStatActiveTasks => 'Active tasks';

  @override
  String get settingsStatPendingToday => 'Pending today';

  @override
  String get settingsStorage => 'Storage';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsAppIntro => 'About the app';

  @override
  String get settingsVersion => 'Version';

  @override
  String get settingsDataStorage => 'Data storage';

  @override
  String get settingsDataStorageSubtitle =>
      'Tasks and chats are stored in local SQLite; the API key is kept in system secure storage';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System default';

  @override
  String get settingsLanguageSubtitle => 'Interface language of the app';

  @override
  String get settingsLanguageChanged => 'Language updated';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChineseSimplified => '简体中文';

  @override
  String get errorBootstrapMessage =>
      'Please restart the app and try again. If the problem persists, check the device storage space.';

  @override
  String get workspaceTitle => 'Workspace';

  @override
  String get workspaceOverviewFailed =>
      'Failed to load the overview. Please try again later.';

  @override
  String get workspaceToolsFailed =>
      'Failed to load tool shortcuts. Please try again later.';

  @override
  String get workspaceMyTools => 'My tools';

  @override
  String get workspaceEditTools => 'Edit tools';

  @override
  String get workspaceEditHint =>
      'Drag to reorder; tap the “−” badge to remove a shortcut.';

  @override
  String get workspaceNoToolsTitle => 'No tools added yet';

  @override
  String get workspaceNoToolsMessage =>
      'Tap “More tools” below to add the tools you use most.';

  @override
  String get workspaceMoreTools => 'More tools';

  @override
  String get workspaceRestoreDefault => 'Restore default layout';

  @override
  String get workspaceRestoreDefaultConfirm =>
      'This clears your custom order and restores the default shortcuts. Tool data itself is not affected.';

  @override
  String get workspaceTooManyHint =>
      'You have many shortcuts. Remove the ones you rarely use to keep this page compact.';

  @override
  String get workspaceToolAddedTip => 'Added to Workspace';

  @override
  String get workspaceToolRemovedTip =>
      'Removed from Workspace. Your data is unaffected.';

  @override
  String get workspaceAssets => 'IT assets';

  @override
  String get workspaceExpiringSoon => 'Expiring in 30 days';

  @override
  String get workspaceOverdue => 'Overdue';

  @override
  String workspaceAddedCount(int count) {
    return '$count added';
  }

  @override
  String get featuresTitle => 'Features';

  @override
  String get moreToolsTitle => 'More tools';

  @override
  String get moreToolsSearchHint =>
      'Search tools by name, description or keyword';

  @override
  String moreToolsAddedCount(int count) {
    return '$count added';
  }

  @override
  String get moreToolsLoading => 'Loading tools…';

  @override
  String get moreToolsEmptyTitle => 'No tools available';

  @override
  String get moreToolsEmptyMessage =>
      'Please make sure the app is fully installed, then try again';

  @override
  String get moreToolsNoMatchTitle => 'No matching tools';

  @override
  String get moreToolsNoMatchMessage =>
      'Try keywords such as “certificate”, “backup” or “JSON”';

  @override
  String get toolAdd => 'Add';

  @override
  String get toolRemove => 'Remove';

  @override
  String get toolAdded => 'Added';

  @override
  String get featureGroupOperations => 'Operations';

  @override
  String get featureGroupSecurity => 'Security';

  @override
  String get featureGroupNetwork => 'Network';

  @override
  String get featureGroupDevelopment => 'Development';

  @override
  String get featurePendingTasksName => 'Pending tasks';

  @override
  String get featurePendingTasksDesc => 'All unprocessed tasks';

  @override
  String get featureAllTasksName => 'All tasks';

  @override
  String get featureAllTasksDesc => 'History, search and filters';

  @override
  String get featureNewTaskName => 'New task';

  @override
  String get featureNewTaskDesc => 'Create one-off or recurring tasks';

  @override
  String get featureCalendarName => 'Task calendar';

  @override
  String get featureCalendarDesc => 'Browse daily tasks by month';

  @override
  String get featureAssetListName => 'IT assets';

  @override
  String get featureAssetListDesc => 'Asset inventory and expiry dates';

  @override
  String get featureAssetOcrName => 'Smart scan';

  @override
  String get featureAssetOcrDesc => 'Recognize text on device and structure it';

  @override
  String get featureAssetImportName => 'Capture assets';

  @override
  String get featureAssetImportDesc =>
      'Photograph cloud resources and import in bulk';

  @override
  String get featureTaskCategoriesName => 'Task categories';

  @override
  String get featureTaskCategoriesDesc =>
      'Manage categories and default reminders';

  @override
  String get featureNotificationHealthName => 'Reminder health check';

  @override
  String get featureNotificationHealthDesc =>
      'Permissions, exact alarms and schedule calibration';

  @override
  String get featureBusinessBackupName => 'Backup and restore';

  @override
  String get featureBusinessBackupDesc =>
      'Local encrypted backup with merge restore';

  @override
  String get featureMfaName => 'Virtual MFA';

  @override
  String get featureMfaDesc => 'Standard TOTP codes';

  @override
  String get featurePasswordGeneratorName => 'Password generator';

  @override
  String get featurePasswordGeneratorDesc =>
      'Cryptographically secure random passwords';

  @override
  String get featureHashName => 'Hash calculator';

  @override
  String get featureHashDesc => 'MD5 / SHA1 / SHA256 / SHA512';

  @override
  String get featureQrName => 'QR code tools';

  @override
  String get featureQrDesc => 'Generate and scan QR codes on device';

  @override
  String get featureSslName => 'SSL certificate check';

  @override
  String get featureSslDesc => 'Expiry, domain match and trust chain';

  @override
  String get featureDnsName => 'DNS lookup';

  @override
  String get featureDnsDesc => 'A / AAAA / CNAME / MX / TXT / NS';

  @override
  String get featureTcpName => 'TCP port check';

  @override
  String get featureTcpDesc => 'Reachability of a host and port';

  @override
  String get featureHttpName => 'HTTP status check';

  @override
  String get featureHttpDesc => 'Status code, response time and headers';

  @override
  String get featureSubnetName => 'IP subnet calculator';

  @override
  String get featureSubnetDesc => 'IPv4 / CIDR ranges and usable hosts';

  @override
  String get featureJsonName => 'JSON formatter';

  @override
  String get featureJsonDesc => 'Format, minify and validate';

  @override
  String get featureBase64Name => 'Base64 codec';

  @override
  String get featureBase64Desc => 'Standard Base64 and Base64URL';

  @override
  String get featureUrlName => 'URL codec';

  @override
  String get featureUrlDesc => 'Whole URL and component modes';

  @override
  String get featureUuidName => 'UUID generator';

  @override
  String get featureUuidDesc => 'UUID v4, batch supported';

  @override
  String get featureTimestampName => 'Timestamp converter';

  @override
  String get featureTimestampDesc => 'Seconds or milliseconds, local and UTC';

  @override
  String get featureCronName => 'Cron parser';

  @override
  String get featureCronDesc => 'Five-field expressions and next run time';

  @override
  String get featureJwtName => 'JWT decoder';

  @override
  String get featureJwtDesc => 'Decode header and payload';

  @override
  String get featureRegexName => 'Regex tester';

  @override
  String get featureRegexDesc => 'Matches, capture groups and positions';

  @override
  String get categoryManageTitle => 'Task category management';

  @override
  String get assetListTitle => 'IT assets';

  @override
  String get aiSettingsTitle => 'AI service configuration';

  @override
  String get aiNotConfigured => 'AI service not configured';

  @override
  String get appAboutLine => 'ToolBox · Order in work, method in life.';

  @override
  String get taskCategorySslCertificateName => 'SSL Certificate Renewal';

  @override
  String get taskCategorySslCertificateDesc =>
      'Issue, deploy and renew certificates';

  @override
  String get taskCategoryServerRenewalName => 'Server Renewal';

  @override
  String get taskCategoryServerRenewalDesc =>
      'Cloud hosts, bare metal and bandwidth renewals';

  @override
  String get taskCategoryDomainRenewalName => 'Domain Renewal';

  @override
  String get taskCategoryDomainRenewalDesc => 'Domain registration and renewal';

  @override
  String get taskCategoryCloudResourceRenewalName => 'Cloud Resource Renewal';

  @override
  String get taskCategoryCloudResourceRenewalDesc =>
      'Object storage, databases, CDN and other resources';

  @override
  String get taskCategorySoftwareLicenseRenewalName =>
      'Software License Renewal';

  @override
  String get taskCategorySoftwareLicenseRenewalDesc =>
      'Commercial software and subscription renewals';

  @override
  String get taskCategoryServerInspectionName => 'Server Inspection';

  @override
  String get taskCategoryServerInspectionDesc =>
      'Log in and check status and resource usage';

  @override
  String get taskCategoryDatabaseInspectionName => 'Database Inspection';

  @override
  String get taskCategoryDatabaseInspectionDesc =>
      'Connections, slow queries and replication status';

  @override
  String get taskCategoryDataBackupCheckName => 'Backup Verification';

  @override
  String get taskCategoryDataBackupCheckDesc =>
      'Confirm backup jobs succeeded and files are readable';

  @override
  String get taskCategoryDataRestoreDrillName => 'Restore Drill';

  @override
  String get taskCategoryDataRestoreDrillDesc =>
      'Verify restorability in an isolated environment';

  @override
  String get taskCategorySystemPatchName => 'System Updates and Patching';

  @override
  String get taskCategorySystemPatchDesc =>
      'Operating system and middleware security patches';

  @override
  String get taskCategorySecurityScanName => 'Security Vulnerability Scan';

  @override
  String get taskCategorySecurityScanDesc =>
      'Host, application and dependency vulnerability scanning';

  @override
  String get taskCategoryAccountPermissionAuditName =>
      'Account and Permission Audit';

  @override
  String get taskCategoryAccountPermissionAuditDesc =>
      'Account inventory and least-privilege review';

  @override
  String get taskCategoryCredentialRotationName =>
      'Key and Credential Rotation';

  @override
  String get taskCategoryCredentialRotationDesc =>
      'Rotate API keys, access keys and private keys';

  @override
  String get taskCategoryLogDiskCleanupName => 'Log and Disk Cleanup';

  @override
  String get taskCategoryLogDiskCleanupDesc =>
      'Archive logs, clear temp files and check disk usage';

  @override
  String get taskCategoryNetworkDeviceInspectionName =>
      'Network and Device Inspection';

  @override
  String get taskCategoryNetworkDeviceInspectionDesc =>
      'Switches, firewalls and link status';

  @override
  String get taskCategoryAppHealthCheckName => 'Application Health Check';

  @override
  String get taskCategoryAppHealthCheckDesc =>
      'Core APIs and dependency availability';

  @override
  String get taskCategoryPerformanceCapacityCheckName =>
      'Performance and Capacity Review';

  @override
  String get taskCategoryPerformanceCapacityCheckDesc =>
      'CPU, memory and storage trends';

  @override
  String get taskCategoryDisasterRecoveryDrillName => 'Disaster Recovery Drill';

  @override
  String get taskCategoryDisasterRecoveryDrillDesc =>
      'Failover drills and emergency plan validation';

  @override
  String get taskCategoryOtherName => 'Other';

  @override
  String get taskCategoryOtherDesc => 'Uncategorized operations tasks';

  @override
  String get weekdayMonday => 'Monday';

  @override
  String get weekdayMondayShort => 'Mon';

  @override
  String get weekdayTuesday => 'Tuesday';

  @override
  String get weekdayTuesdayShort => 'Tue';

  @override
  String get weekdayWednesday => 'Wednesday';

  @override
  String get weekdayWednesdayShort => 'Wed';

  @override
  String get weekdayThursday => 'Thursday';

  @override
  String get weekdayThursdayShort => 'Thu';

  @override
  String get weekdayFriday => 'Friday';

  @override
  String get weekdayFridayShort => 'Fri';

  @override
  String get weekdaySaturday => 'Saturday';

  @override
  String get weekdaySaturdayShort => 'Sat';

  @override
  String get weekdaySunday => 'Sunday';

  @override
  String get weekdaySundayShort => 'Sun';

  @override
  String get relativeToday => 'Today';

  @override
  String get relativeYesterday => 'Yesterday';

  @override
  String get relativeTomorrow => 'Tomorrow';

  @override
  String get relativeJustNow => 'just now';

  @override
  String relativeOverdue(String duration) {
    return 'Overdue $duration';
  }

  @override
  String relativeAfter(String duration) {
    return 'in $duration';
  }

  @override
  String get durationLessThanMinute => 'less than a minute';

  @override
  String durationMinutes(int count) {
    return '$count min';
  }

  @override
  String durationHours(int count) {
    return '$count h';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String durationDays(int count) {
    return '$count d';
  }

  @override
  String durationDaysHours(int days, int hours) {
    return '$days d $hours h';
  }

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonLoadMore => 'Load more';

  @override
  String get commonExpandAll => 'Expand all';

  @override
  String get commonCollapseAll => 'Collapse all';

  @override
  String get commonCheck => 'Check';

  @override
  String get pendingTasksTitle => 'Pending tasks';

  @override
  String get pendingLoading => 'Loading tasks…';

  @override
  String get pendingEmptyTitle => 'No pending tasks';

  @override
  String get pendingEmptyMessage =>
      'Tap the button in the bottom right corner to create your first task';

  @override
  String get taskAddTask => 'New task';

  @override
  String get taskTodayPending => 'Pending today';

  @override
  String get taskOverdue => 'Overdue';

  @override
  String get taskAllOpen => 'All pending';

  @override
  String get taskSchedule => 'Schedule';

  @override
  String taskItemCount(int count) {
    return '$count tasks';
  }

  @override
  String taskOverdueCount(int count) {
    return 'Overdue $count';
  }

  @override
  String get notificationDenied =>
      'Notifications are off, reminders may not arrive';

  @override
  String get notificationDeniedAction => 'Turn on';

  @override
  String get notificationExactAction => 'Allow exact alarms';

  @override
  String get taskMarkComplete => 'Mark as completed';

  @override
  String get taskCompleteAndGenerate => 'Complete and create next task';

  @override
  String get taskGenerateNext => 'Create next task';

  @override
  String taskExpiresAt(String date) {
    return 'Expires $date';
  }

  @override
  String taskCompletedAt(String date) {
    return 'Completed $date';
  }

  @override
  String get taskHandleTitle => 'Handle task';

  @override
  String get taskOnlyComplete => 'Mark as completed only';

  @override
  String get taskOnlyCompleteSubtitle =>
      'Ends this task without creating a new one';

  @override
  String get taskCompleteAndGenerateSubtitle =>
      'Schedules the next reminder using the category policy';

  @override
  String taskGeneratedNext(String time) {
    return 'Next task created, reminder at $time.';
  }

  @override
  String get taskCancelMessage =>
      'After cancelling, this task will no longer remind you and will not count as completed.';

  @override
  String get taskDeleteMessage =>
      'Deleting cancels all pending reminders and stops future occurrences. Completed history is kept.';

  @override
  String get commonCancelDone => 'Cancelled';

  @override
  String get taskDeleteConfirmTitle => 'Delete task';

  @override
  String get taskCancelConfirmTitle => 'Cancel this task';

  @override
  String get taskStopRepeatConfirmTitle => 'Stop repeating';

  @override
  String get snoozeTitle => 'Snooze';

  @override
  String get taskCancelThis => 'Cancel this task';

  @override
  String get taskStopRepeat => 'Stop repeating';

  @override
  String get snoozedMessage => 'Snoozed';

  @override
  String get taskCancelled => 'Task cancelled';

  @override
  String get taskDeleted => 'Task deleted';

  @override
  String get repeatStopped => 'Repeating stopped';

  @override
  String get stopRepeat => 'Stop repeating';

  @override
  String get stopRepeatConfirm =>
      'New occurrences will no longer be created. Existing pending tasks can still be handled.';

  @override
  String get snoozeDescription =>
      'Snoozing only affects this reminder; the repeat rule stays unchanged.';

  @override
  String get commonSnooze => 'Snooze';

  @override
  String get taskCompleted => 'Marked as completed';

  @override
  String get notifChannelName => 'ToolBox reminders';

  @override
  String get notifChannelDescription =>
      'Scheduled reminders for tasks and recurring checks';

  @override
  String get notifActionComplete => 'Mark done';

  @override
  String get notifActionSnooze => 'Remind later';

  @override
  String get notifActionOpen => 'View task';

  @override
  String get notifTestTitle => 'Test reminder';

  @override
  String get notifTestBody =>
      'If you can see this notification, the local notification channel and permission are working.';

  @override
  String notifOverdueTitle(int count) {
    return '$count tasks are overdue';
  }

  @override
  String get notifOverdueBody =>
      'Open the app to review and handle them. To avoid noise, overdue reminders are bundled into a single notification.';

  @override
  String notifPlannedAt(String time) {
    return 'Scheduled: $time';
  }

  @override
  String notifReconcileSummary(
    int registered,
    int deferred,
    int cancelled,
    int expired,
    int waiting,
    int failed,
  ) {
    return 'Registered $registered · deferred $deferred · cleaned $cancelled · expired $expired · waiting $waiting · failed $failed';
  }

  @override
  String get notifHealthTitle => 'Reminder health check';

  @override
  String get notifHealthRefreshTip => 'Refresh';

  @override
  String get notifHealthLoading => 'Checking reminder status…';

  @override
  String get notifHealthLoadFailed => 'Check failed, please try again later';

  @override
  String get notifHealthRequestNoResult =>
      'Request failed: no result from the system. Try again or enable it manually in system settings';

  @override
  String get notifSectionPermission => 'Permissions and system limits';

  @override
  String get notifSectionSchedule => 'Scheduling overview';

  @override
  String get notifSectionActions => 'Available actions';

  @override
  String get notifPermissionLabel => 'Notification permission';

  @override
  String get notifPermissionCheckFailed => 'Check failed, retry';

  @override
  String get notifPermissionOn => 'On';

  @override
  String get notifPermissionOff => 'Off';

  @override
  String get notifPermissionPlatformUnsupported =>
      'Local notifications are not supported on this platform';

  @override
  String get notifExactAlarmLabel => 'Exact alarms';

  @override
  String get notifExactAlarmIos =>
      'iOS uses system notifications and needs no extra permission';

  @override
  String get notifExactAlarmSdkOld => 'This system needs no extra permission';

  @override
  String get notifExactAlarmGranted => 'Granted';

  @override
  String get notifExactAlarmNotGranted =>
      'Not granted, reminders may be delayed';

  @override
  String get notifBatteryLabel => 'Battery optimization';

  @override
  String get notifBatteryIosUnknown => 'Unknown (no such setting on iOS)';

  @override
  String get notifBatteryUnknown =>
      'Unknown (cannot be detected on this device)';

  @override
  String get notifBatteryIgnored => 'Exempt from battery optimization';

  @override
  String get notifBatteryRestricted =>
      'Restricted by battery optimization, reminders may be delayed';

  @override
  String get notifBackgroundLabel => 'Background restrictions';

  @override
  String get notifBackgroundUnknown =>
      'Unknown (vendor background policy is not exposed by the system)';

  @override
  String get notifBackgroundRestricted =>
      'The system restricts background activity';

  @override
  String get notifBackgroundUnrestricted => 'Not restricted';

  @override
  String get notifTimezoneLabel => 'Device time zone';

  @override
  String get notifSystemVersionLabel => 'System version';

  @override
  String get notifServiceLabel => 'Notification service';

  @override
  String get notifServiceReady => 'Initialized';

  @override
  String get notifServiceNotReady => 'Not initialized (reminders unavailable)';

  @override
  String get notifOpenTasksLabel => 'Unhandled tasks';

  @override
  String get notifRegisteredLabel => 'Registered notifications';

  @override
  String get notifWaitingLabel => 'Waiting to be scheduled';

  @override
  String get notifDeferredLabel => 'Deferred reminders';

  @override
  String get notifFailedLabel => 'Scheduling failures';

  @override
  String notifOpenTasksCount(int count) {
    return '$count unhandled';
  }

  @override
  String notifRegisteredCount(int count) {
    return '$count (registered only, not proof of delivery)';
  }

  @override
  String notifCountPlain(int count) {
    return '$count';
  }

  @override
  String notifDeferredCount(int count) {
    return '$count (inexact)';
  }

  @override
  String get notifLastSyncLabel => 'Last sync';

  @override
  String get notifNeverSynced => 'Not synced yet';

  @override
  String get notifSyncResultLabel => 'Sync result';

  @override
  String get notifNextReminderLabel => 'Next reminder';

  @override
  String get notifNoNextReminder => 'No reminder scheduled';

  @override
  String get notifRequestPermission => 'Request notification permission';

  @override
  String get notifBatteryWhitelist => 'Battery optimization whitelist';

  @override
  String get notifOpenSettings => 'Open notification settings';

  @override
  String get notifSendTest => 'Send test notification';

  @override
  String get notifRepairNow => 'Repair now';

  @override
  String notifFailureLogCount(int count) {
    return 'Scheduling failures ($count)';
  }

  @override
  String get notifPermissionVsExactHint =>
      'Notification permission and exact alarms are different: the former controls whether notifications can be posted, the latter decides whether they arrive on time. Android 12 and below need no exact alarm permission.';

  @override
  String get notifRegisteredDisclaimer =>
      '\"Registered\" only means the notification has been handed to the system; it is not proof of delivery. After a force stop, vendor background cleanup, revoked notification permission or a revoked exact alarm permission, reminders may be delayed or never delivered. On iOS the pending notification limit is 64 when the app has not been opened for a long time, so this app keeps the nearest 60 and schedules them on a rolling basis.';

  @override
  String get notifPermissionGrantedToast => 'Notification permission enabled';

  @override
  String get notifPermissionDeniedToast =>
      'Notification permission not granted, please enable it manually in system settings';

  @override
  String get notifBatterySettingsOpenedToast =>
      'Opened battery optimization settings';

  @override
  String get notifBatterySettingsManualToast =>
      'This device cannot open it automatically, please allow background activity manually in system settings';

  @override
  String notifOpenSettingsFailed(String app) {
    return 'Cannot open settings automatically. Go to System settings → Notifications → $app';
  }

  @override
  String get notifTestSentToast =>
      'Test notification sent. If you do not see it, check notification permission and Do Not Disturb';

  @override
  String notifRepairPartial(int failed) {
    return 'Repair finished, $failed still failing';
  }

  @override
  String notifRepaired(String summary) {
    return 'Notifications recalibrated: $summary';
  }

  @override
  String get notifRepairFailed => 'Repair failed, please try again later';

  @override
  String get notifFailureLogTitle => 'Scheduling failures';

  @override
  String get notifNoFailures => 'No scheduling failures recorded';

  @override
  String notifFailureLine(String time, int count) {
    return 'Reminder $time · failed $count times';
  }

  @override
  String get notifRetryPermissionCheck => 'Retry permission check';

  @override
  String get notifExactAlarmGrantedButton => 'Exact alarms granted';

  @override
  String get notifOpeningSettings => 'Opening system settings…';

  @override
  String get notifRequestAlarmPermission => 'Request exact alarm permission';

  @override
  String get notifExactAlarmNoNeedPlatform =>
      'This platform needs no exact alarm permission';

  @override
  String get notifExactAlarmNoNeedSdk =>
      'This system (Android 12 or below) needs no extra permission';

  @override
  String get notifExactAlarmAlreadyOn =>
      'Exact alarm permission is already enabled';

  @override
  String get notifExactAlarmJustOn =>
      'Exact alarm permission enabled, recalibrating reminders';

  @override
  String get notifExactAlarmStillOff =>
      'Exact alarm permission is still off, so reminders may be delayed. Tap again, or enable it in system settings';

  @override
  String get notifExactAlarmOpenedSettings =>
      'The system permission page is open; it refreshes automatically when you return. If it still reports as off, check it manually in system settings';

  @override
  String get notifExactAlarmAppDetails =>
      'The app details page is open. Allow \"Alarms & reminders\" manually; the path may differ between vendors';

  @override
  String get notifExactAlarmUnavailable =>
      'Cannot open the system permission page. Go to Settings → Apps → ToolBox → Permissions and allow alarms & reminders';

  @override
  String get notifInitFailed =>
      'Notification service failed to initialize; reminders may not work';

  @override
  String get notifScheduleFailed =>
      'Failed to register the reminder, please check notification permission';

  @override
  String get notifTimePassed =>
      'The reminder time has passed, cannot register a notification';

  @override
  String get notifTestFailed =>
      'Failed to send the test notification, please check notification permission';

  @override
  String get notifErrorExactAlarmDegraded =>
      'Exact alarm permission is missing, the system may deliver the reminder late';

  @override
  String get mfaBackupTitle => 'Encrypted backup and restore';

  @override
  String get mfaBackupIntro =>
      'The authenticator backup is fully independent from the regular data backup. The file is encrypted with AES-256-GCM and the password is held by you only; this app never stores it, and a lost password cannot be recovered. Export a fresh backup after switching devices.';

  @override
  String get mfaBackupExportSection => 'Export encrypted backup';

  @override
  String get mfaBackupPasswordLabel => 'Backup password';

  @override
  String get mfaBackupPasswordHint =>
      'At least 8 characters, mixing upper and lower case, digits and symbols';

  @override
  String get mfaBackupPasswordConfirmLabel => 'Repeat password';

  @override
  String get mfaBackupExportAction => 'Export encrypted backup';

  @override
  String get mfaBackupPasswordTooShort =>
      'The backup password must be at least 8 characters';

  @override
  String get mfaBackupPasswordMismatch => 'The two passwords do not match';

  @override
  String get mfaBackupConfirmExportTitle => 'Export authenticator backup';

  @override
  String get mfaBackupConfirmExportMessage =>
      'The backup file contains your MFA secrets. Anyone who has this file and the password can generate verification codes. A lost password cannot be recovered and this app does not store it.';

  @override
  String get mfaBackupConfirmExportAction => 'I understand, export';

  @override
  String get mfaBackupExportedToast => 'Backup exported';

  @override
  String get mfaBackupExportedTitle =>
      'The backup file has been saved to the app\'s private directory';

  @override
  String get mfaBackupCopyPath => 'Copy path';

  @override
  String get mfaBackupPathCopied => 'Path copied';

  @override
  String get mfaBackupTransferHint =>
      'Move the file to a safe place (such as an encrypted USB drive) and delete the extra copies on this device.';

  @override
  String get mfaBackupImportSection => 'Restore from backup';

  @override
  String get mfaBackupPickFile => 'Choose backup file';

  @override
  String get mfaBackupPickFileDialog => 'Choose authenticator backup file';

  @override
  String get mfaBackupFileInfoTitle => 'File information';

  @override
  String get mfaBackupFormatVersion => 'Format version';

  @override
  String get mfaBackupAppVersion => 'App version';

  @override
  String get mfaBackupCreatedAt => 'Created at';

  @override
  String get mfaBackupAccountCount => 'Accounts';

  @override
  String get mfaBackupFileSize => 'File size';

  @override
  String get mfaBackupPasswordRequired => 'Please enter the backup password';

  @override
  String get mfaBackupDecryptAction => 'Decrypt and restore';

  @override
  String get mfaBackupImportDoneTitle => 'Restore finished';

  @override
  String get mfaBackupImportDoneAction => 'Got it';

  @override
  String get mfaBackupVerifyToExport =>
      'Verify your identity to export the authenticator backup';

  @override
  String get mfaBackupVerifyToImport =>
      'Verify your identity to restore the authenticator backup';

  @override
  String get commonListSeparator => ', ';

  @override
  String errAiOutboundBlocked(String kinds) {
    return 'The content contains what looks like an authentication credential ($kinds). Sending has been blocked to avoid leaking it. Please remove the link, key or private key and try again.';
  }

  @override
  String get errAiKeyInvalid =>
      'The API key is invalid or has no access, please check the configuration';

  @override
  String get errAiQuotaExhausted =>
      'Insufficient balance, please top up and try again';

  @override
  String get errAiRateLimited =>
      'Too many requests or the quota is limited, please try again later';

  @override
  String get errAiEndpointNotFound =>
      'The endpoint or model does not exist, please check the base URL and model name';

  @override
  String errAiServerUnavailable(String status) {
    return 'The AI service is temporarily unavailable ($status), please try again later';
  }

  @override
  String get errAiServerError => 'The AI service returned an error';

  @override
  String get errAiTimeout =>
      'The AI request timed out, please check the network or increase the timeout';

  @override
  String get errAiNetwork =>
      'Cannot reach the AI service, please check the network and base URL';

  @override
  String get errAiCancelled => 'Generation stopped';

  @override
  String get errAiFailed => 'AI request failed, please try again later';

  @override
  String get errAiBadResponse => 'The AI service returned unrecognizable data';

  @override
  String get errAiNoChoices => 'The AI service did not return a valid reply';

  @override
  String get errAiEmptyStream => 'The AI service did not return a data stream';

  @override
  String get errAiNoReply =>
      'The AI did not produce a reply after several queries, please rephrase and try again';

  @override
  String get errAiStreamNotSupported =>
      'The AI service does not support streaming';

  @override
  String errDbVersionDowngrade(String file, String code) {
    return 'The local database version (v$file) is newer than this app (v$code). Install the newer version to open it; existing data is kept as is.';
  }

  @override
  String errDbVersionMissingMigration(String file, String code) {
    return 'Cannot upgrade the local database from v$file to v$code because a migration is missing. Existing data is kept as is.';
  }

  @override
  String get errMfaLocked =>
      'The authenticator is locked, please verify your identity first';

  @override
  String get errMfaSecretMissing =>
      'The local secret is missing, so this account cannot generate codes. Re-enter it or restore from an encrypted backup';

  @override
  String get errMfaExportNeedsReauth =>
      'Exporting all secrets is a high-risk operation, please verify your identity again';

  @override
  String get errMfaExportSessionExpired =>
      'Identity verification expired during export, please verify again and retry';

  @override
  String mfaImportRestored(int count) {
    return 'Restored $count accounts';
  }

  @override
  String mfaImportSkipped(int count) {
    return 'skipped $count duplicates';
  }

  @override
  String mfaImportFailed(int count) {
    return '$count failed';
  }

  @override
  String mfaImportFavorites(int count) {
    return '$count favorites not applied';
  }

  @override
  String restoreSummaryImported(int count) {
    return 'Merged $count records';
  }

  @override
  String restoreSummarySkipped(int count) {
    return 'skipped $count existing';
  }

  @override
  String restoreSummaryFilesRestored(int count) {
    return 'restored $count attachments';
  }

  @override
  String restoreSummaryFilesSkipped(int count) {
    return '$count attachments already present';
  }

  @override
  String restoreSummaryFilesFailed(int count) {
    return '$count attachments failed';
  }

  @override
  String restoreSummaryFilesConflict(int count) {
    return '$count attachment conflicts (local files kept)';
  }

  @override
  String get restoreSummaryNotificationsPending => 'reminders awaiting re-sync';

  @override
  String get restoreSummaryFtsPending => 'search index awaiting rebuild';

  @override
  String get restoreSummaryPartial => 'partially successful, see details';

  @override
  String restoreWarningAttachmentsFailed(int count) {
    return '$count attachments could not be written; the related documents may be temporarily unavailable';
  }

  @override
  String restoreWarningAttachmentConflicts(int count) {
    return '$count attachments differ from existing local files, which were kept; handle manually if you need the backup copies';
  }

  @override
  String get restoreWarningFtsFailed =>
      'Failed to rebuild the knowledge full-text index; search may be incomplete (retried on next launch)';

  @override
  String get restoreWarningNotifications =>
      'Backup data restored, but local reminders need re-syncing (calibrate manually in settings)';

  @override
  String get errMfaReplaceInProgress =>
      'This account is already changing its key, please try again later';

  @override
  String get errMfaReplaceStale =>
      'The account was modified by another operation, please refresh and try again';

  @override
  String get errMfaAccountDeleted =>
      'The account has been deleted, its key cannot be replaced';

  @override
  String get errMfaSecretReplaceFailed =>
      'Failed to save the new key. The original key is unchanged; check the system secure storage and retry';

  @override
  String get errMfaParamCommitFailed =>
      'Failed to update the account parameters. The original key and parameters are still valid, please retry';
}
