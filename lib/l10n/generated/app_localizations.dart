import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'ToolBox'**
  String get appName;

  /// No description provided for @appSlogan.
  ///
  /// In en, this message translates to:
  /// **'Order in work, method in life.'**
  String get appSlogan;

  /// No description provided for @appDescription.
  ///
  /// In en, this message translates to:
  /// **'ToolBox is a local-first personal utility suite that brings task management, a knowledge base, IT asset tracking, security verification and developer/network tools together in one app.'**
  String get appDescription;

  /// No description provided for @appVersionName.
  ///
  /// In en, this message translates to:
  /// **'V3.4.0 Application identity and internationalization'**
  String get appVersionName;

  /// No description provided for @commonOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get commonOk;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @commonReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get commonReset;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get commonDone;

  /// No description provided for @commonMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get commonMore;

  /// No description provided for @commonDetail.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get commonDetail;

  /// No description provided for @commonConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get commonConfirm;

  /// No description provided for @commonCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get commonCopy;

  /// No description provided for @commonCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get commonCopied;

  /// No description provided for @commonSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get commonSearch;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get commonAdd;

  /// No description provided for @commonRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get commonRemove;

  /// No description provided for @commonLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get commonLoading;

  /// No description provided for @commonLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load, please try again later'**
  String get commonLoadFailed;

  /// No description provided for @commonOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed, please try again later'**
  String get commonOperationFailed;

  /// No description provided for @commonRetryLater.
  ///
  /// In en, this message translates to:
  /// **'Please try again later'**
  String get commonRetryLater;

  /// No description provided for @commonNoMoreData.
  ///
  /// In en, this message translates to:
  /// **'No more items'**
  String get commonNoMoreData;

  /// No description provided for @commonLoadMoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load more, pull down to refresh'**
  String get commonLoadMoreFailed;

  /// No description provided for @commonPullToRefresh.
  ///
  /// In en, this message translates to:
  /// **'Pull down to refresh'**
  String get commonPullToRefresh;

  /// No description provided for @commonProcessing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get commonProcessing;

  /// No description provided for @commonUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get commonUnknown;

  /// No description provided for @commonNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get commonNotSet;

  /// No description provided for @commonNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get commonNone;

  /// No description provided for @commonEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get commonEnabled;

  /// No description provided for @commonDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get commonDisabled;

  /// No description provided for @commonGranted.
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get commonGranted;

  /// No description provided for @commonNotGranted.
  ///
  /// In en, this message translates to:
  /// **'Not granted'**
  String get commonNotGranted;

  /// No description provided for @commonApply.
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get commonApply;

  /// No description provided for @commonGoToSettings.
  ///
  /// In en, this message translates to:
  /// **'Go to settings'**
  String get commonGoToSettings;

  /// No description provided for @commonRecords.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No records} =1{1 record} other{{count} records}}'**
  String commonRecords(int count);

  /// No description provided for @commonItems.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No items} =1{1 item} other{{count} items}}'**
  String commonItems(int count);

  /// No description provided for @commonDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{0 days} =1{1 day} other{{count} days}}'**
  String commonDays(int count);

  /// No description provided for @commonItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{0 items} =1{1 item} other{{count} items}}'**
  String commonItemCount(int count);

  /// No description provided for @navTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get navTasks;

  /// No description provided for @navWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get navWorkspace;

  /// No description provided for @navKnowledge.
  ///
  /// In en, this message translates to:
  /// **'Knowledge'**
  String get navKnowledge;

  /// No description provided for @tabAllTasks.
  ///
  /// In en, this message translates to:
  /// **'All tasks'**
  String get tabAllTasks;

  /// No description provided for @tabAssistant.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant'**
  String get tabAssistant;

  /// No description provided for @errorNetworkTimeout.
  ///
  /// In en, this message translates to:
  /// **'Network request timed out'**
  String get errorNetworkTimeout;

  /// No description provided for @errorPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Permission not granted'**
  String get errorPermissionDenied;

  /// No description provided for @errorDataNotFound.
  ///
  /// In en, this message translates to:
  /// **'Record not found'**
  String get errorDataNotFound;

  /// No description provided for @errorInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Invalid input'**
  String get errorInvalidInput;

  /// No description provided for @errorBackupFailed.
  ///
  /// In en, this message translates to:
  /// **'Backup failed'**
  String get errorBackupFailed;

  /// No description provided for @errorRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed'**
  String get errorRestoreFailed;

  /// No description provided for @errorAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get errorAuthenticationFailed;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorUnknown;

  /// No description provided for @errorBootstrapFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to initialize the app'**
  String get errorBootstrapFailed;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsThemeMode;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications and permissions'**
  String get settingsNotifications;

  /// No description provided for @settingsNotificationPermission.
  ///
  /// In en, this message translates to:
  /// **'Notification permission'**
  String get settingsNotificationPermission;

  /// No description provided for @settingsNotificationChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get settingsNotificationChecking;

  /// No description provided for @settingsNotificationUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Local notifications are not supported on this platform'**
  String get settingsNotificationUnsupported;

  /// No description provided for @settingsNotificationGrantedTip.
  ///
  /// In en, this message translates to:
  /// **'Notification permission granted'**
  String get settingsNotificationGrantedTip;

  /// No description provided for @settingsNotificationDeniedTip.
  ///
  /// In en, this message translates to:
  /// **'Notification permission not granted, please enable it in system settings'**
  String get settingsNotificationDeniedTip;

  /// No description provided for @settingsNotificationHealth.
  ///
  /// In en, this message translates to:
  /// **'Reminder health check'**
  String get settingsNotificationHealth;

  /// No description provided for @settingsNotificationHealthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Permissions, exact alarms, scheduled count and anomalies'**
  String get settingsNotificationHealthSubtitle;

  /// No description provided for @settingsExactAlarm.
  ///
  /// In en, this message translates to:
  /// **'Exact alarms'**
  String get settingsExactAlarm;

  /// No description provided for @settingsExactAlarmAllowed.
  ///
  /// In en, this message translates to:
  /// **'Exact reminders allowed'**
  String get settingsExactAlarmAllowed;

  /// No description provided for @settingsExactAlarmDenied.
  ///
  /// In en, this message translates to:
  /// **'Exact alarm permission is off, reminders may be delayed'**
  String get settingsExactAlarmDenied;

  /// No description provided for @settingsTaskCategories.
  ///
  /// In en, this message translates to:
  /// **'Task categories'**
  String get settingsTaskCategories;

  /// No description provided for @settingsTaskCategoriesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage categories, icons and default reminder policies'**
  String get settingsTaskCategoriesSubtitle;

  /// No description provided for @settingsAssets.
  ///
  /// In en, this message translates to:
  /// **'IT assets'**
  String get settingsAssets;

  /// No description provided for @settingsAssetsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan assets, track expiry dates and renewal reminders'**
  String get settingsAssetsSubtitle;

  /// No description provided for @settingsAiService.
  ///
  /// In en, this message translates to:
  /// **'AI service'**
  String get settingsAiService;

  /// No description provided for @settingsSecurityBackup.
  ///
  /// In en, this message translates to:
  /// **'Security and backup'**
  String get settingsSecurityBackup;

  /// No description provided for @settingsMfa.
  ///
  /// In en, this message translates to:
  /// **'Virtual MFA authenticator'**
  String get settingsMfa;

  /// No description provided for @settingsMfaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Standard TOTP codes, secrets kept in system secure storage'**
  String get settingsMfaSubtitle;

  /// No description provided for @settingsMfaBackup.
  ///
  /// In en, this message translates to:
  /// **'Authenticator encrypted backup'**
  String get settingsMfaBackup;

  /// No description provided for @settingsMfaBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Separate encrypted file, not included in regular backups'**
  String get settingsMfaBackupSubtitle;

  /// No description provided for @settingsDataBackup.
  ///
  /// In en, this message translates to:
  /// **'Data backup and restore'**
  String get settingsDataBackup;

  /// No description provided for @settingsDataBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks, assets, knowledge base, chats and tool preferences'**
  String get settingsDataBackupSubtitle;

  /// No description provided for @settingsWorkspaceKnowledge.
  ///
  /// In en, this message translates to:
  /// **'Workspace and knowledge base'**
  String get settingsWorkspaceKnowledge;

  /// No description provided for @settingsWorkspaceOverview.
  ///
  /// In en, this message translates to:
  /// **'Show operations overview'**
  String get settingsWorkspaceOverview;

  /// No description provided for @settingsWorkspaceOverviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s tasks, overdue items and asset expiry'**
  String get settingsWorkspaceOverviewSubtitle;

  /// No description provided for @settingsWorkspaceFavorites.
  ///
  /// In en, this message translates to:
  /// **'Show frequently used tools'**
  String get settingsWorkspaceFavorites;

  /// No description provided for @settingsWorkspaceRecent.
  ///
  /// In en, this message translates to:
  /// **'Show recently used'**
  String get settingsWorkspaceRecent;

  /// No description provided for @settingsAiFloating.
  ///
  /// In en, this message translates to:
  /// **'Enable global AI floating entry'**
  String get settingsAiFloating;

  /// No description provided for @settingsAiFloatingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hidden automatically on sensitive pages'**
  String get settingsAiFloatingSubtitle;

  /// No description provided for @settingsKnowledgeVersionRetention.
  ///
  /// In en, this message translates to:
  /// **'Knowledge versions kept'**
  String get settingsKnowledgeVersionRetention;

  /// No description provided for @settingsKnowledgeVersionRetentionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep the {count} most recent published versions'**
  String settingsKnowledgeVersionRetentionSubtitle(int count);

  /// No description provided for @settingsKnowledgeFullTextSearch.
  ///
  /// In en, this message translates to:
  /// **'Knowledge full-text search'**
  String get settingsKnowledgeFullTextSearch;

  /// No description provided for @settingsDataStats.
  ///
  /// In en, this message translates to:
  /// **'Data statistics'**
  String get settingsDataStats;

  /// No description provided for @settingsStatTotalTasks.
  ///
  /// In en, this message translates to:
  /// **'Total records'**
  String get settingsStatTotalTasks;

  /// No description provided for @settingsStatActiveTasks.
  ///
  /// In en, this message translates to:
  /// **'Active tasks'**
  String get settingsStatActiveTasks;

  /// No description provided for @settingsStatPendingToday.
  ///
  /// In en, this message translates to:
  /// **'Pending today'**
  String get settingsStatPendingToday;

  /// No description provided for @settingsStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsStorage;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsAppIntro.
  ///
  /// In en, this message translates to:
  /// **'About the app'**
  String get settingsAppIntro;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get settingsVersion;

  /// No description provided for @settingsDataStorage.
  ///
  /// In en, this message translates to:
  /// **'Data storage'**
  String get settingsDataStorage;

  /// No description provided for @settingsDataStorageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks and chats are stored in local SQLite; the API key is kept in system secure storage'**
  String get settingsDataStorageSubtitle;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Interface language of the app'**
  String get settingsLanguageSubtitle;

  /// No description provided for @settingsLanguageChanged.
  ///
  /// In en, this message translates to:
  /// **'Language updated'**
  String get settingsLanguageChanged;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChineseSimplified.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageChineseSimplified;

  /// No description provided for @errorBootstrapMessage.
  ///
  /// In en, this message translates to:
  /// **'Please restart the app and try again. If the problem persists, check the device storage space.'**
  String get errorBootstrapMessage;

  /// No description provided for @workspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get workspaceTitle;

  /// No description provided for @workspaceOverviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load the overview. Please try again later.'**
  String get workspaceOverviewFailed;

  /// No description provided for @workspaceToolsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load tool shortcuts. Please try again later.'**
  String get workspaceToolsFailed;

  /// No description provided for @workspaceMyTools.
  ///
  /// In en, this message translates to:
  /// **'My tools'**
  String get workspaceMyTools;

  /// No description provided for @workspaceEditTools.
  ///
  /// In en, this message translates to:
  /// **'Edit tools'**
  String get workspaceEditTools;

  /// No description provided for @workspaceEditHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder; tap the “−” badge to remove a shortcut.'**
  String get workspaceEditHint;

  /// No description provided for @workspaceNoToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'No tools added yet'**
  String get workspaceNoToolsTitle;

  /// No description provided for @workspaceNoToolsMessage.
  ///
  /// In en, this message translates to:
  /// **'Tap “More tools” below to add the tools you use most.'**
  String get workspaceNoToolsMessage;

  /// No description provided for @workspaceMoreTools.
  ///
  /// In en, this message translates to:
  /// **'More tools'**
  String get workspaceMoreTools;

  /// No description provided for @workspaceRestoreDefault.
  ///
  /// In en, this message translates to:
  /// **'Restore default layout'**
  String get workspaceRestoreDefault;

  /// No description provided for @workspaceRestoreDefaultConfirm.
  ///
  /// In en, this message translates to:
  /// **'This clears your custom order and restores the default shortcuts. Tool data itself is not affected.'**
  String get workspaceRestoreDefaultConfirm;

  /// No description provided for @workspaceTooManyHint.
  ///
  /// In en, this message translates to:
  /// **'You have many shortcuts. Remove the ones you rarely use to keep this page compact.'**
  String get workspaceTooManyHint;

  /// No description provided for @workspaceToolAddedTip.
  ///
  /// In en, this message translates to:
  /// **'Added to Workspace'**
  String get workspaceToolAddedTip;

  /// No description provided for @workspaceToolRemovedTip.
  ///
  /// In en, this message translates to:
  /// **'Removed from Workspace. Your data is unaffected.'**
  String get workspaceToolRemovedTip;

  /// No description provided for @workspaceAssets.
  ///
  /// In en, this message translates to:
  /// **'IT assets'**
  String get workspaceAssets;

  /// No description provided for @workspaceExpiringSoon.
  ///
  /// In en, this message translates to:
  /// **'Expiring in 30 days'**
  String get workspaceExpiringSoon;

  /// No description provided for @workspaceOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get workspaceOverdue;

  /// No description provided for @workspaceAddedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String workspaceAddedCount(int count);

  /// No description provided for @featuresTitle.
  ///
  /// In en, this message translates to:
  /// **'Features'**
  String get featuresTitle;

  /// No description provided for @moreToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'More tools'**
  String get moreToolsTitle;

  /// No description provided for @moreToolsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search tools by name, description or keyword'**
  String get moreToolsSearchHint;

  /// No description provided for @moreToolsAddedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String moreToolsAddedCount(int count);

  /// No description provided for @moreToolsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading tools…'**
  String get moreToolsLoading;

  /// No description provided for @moreToolsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No tools available'**
  String get moreToolsEmptyTitle;

  /// No description provided for @moreToolsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Please make sure the app is fully installed, then try again'**
  String get moreToolsEmptyMessage;

  /// No description provided for @moreToolsNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching tools'**
  String get moreToolsNoMatchTitle;

  /// No description provided for @moreToolsNoMatchMessage.
  ///
  /// In en, this message translates to:
  /// **'Try keywords such as “certificate”, “backup” or “JSON”'**
  String get moreToolsNoMatchMessage;

  /// No description provided for @toolAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get toolAdd;

  /// No description provided for @toolRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get toolRemove;

  /// No description provided for @toolAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get toolAdded;

  /// No description provided for @featureGroupOperations.
  ///
  /// In en, this message translates to:
  /// **'Operations'**
  String get featureGroupOperations;

  /// No description provided for @featureGroupSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get featureGroupSecurity;

  /// No description provided for @featureGroupNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get featureGroupNetwork;

  /// No description provided for @featureGroupDevelopment.
  ///
  /// In en, this message translates to:
  /// **'Development'**
  String get featureGroupDevelopment;

  /// No description provided for @featurePendingTasksName.
  ///
  /// In en, this message translates to:
  /// **'Pending tasks'**
  String get featurePendingTasksName;

  /// No description provided for @featurePendingTasksDesc.
  ///
  /// In en, this message translates to:
  /// **'All unprocessed tasks'**
  String get featurePendingTasksDesc;

  /// No description provided for @featureAllTasksName.
  ///
  /// In en, this message translates to:
  /// **'All tasks'**
  String get featureAllTasksName;

  /// No description provided for @featureAllTasksDesc.
  ///
  /// In en, this message translates to:
  /// **'History, search and filters'**
  String get featureAllTasksDesc;

  /// No description provided for @featureNewTaskName.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get featureNewTaskName;

  /// No description provided for @featureNewTaskDesc.
  ///
  /// In en, this message translates to:
  /// **'Create one-off or recurring tasks'**
  String get featureNewTaskDesc;

  /// No description provided for @featureCalendarName.
  ///
  /// In en, this message translates to:
  /// **'Task calendar'**
  String get featureCalendarName;

  /// No description provided for @featureCalendarDesc.
  ///
  /// In en, this message translates to:
  /// **'Browse daily tasks by month'**
  String get featureCalendarDesc;

  /// No description provided for @featureAssetListName.
  ///
  /// In en, this message translates to:
  /// **'IT assets'**
  String get featureAssetListName;

  /// No description provided for @featureAssetListDesc.
  ///
  /// In en, this message translates to:
  /// **'Asset inventory and expiry dates'**
  String get featureAssetListDesc;

  /// No description provided for @featureAssetOcrName.
  ///
  /// In en, this message translates to:
  /// **'Smart scan'**
  String get featureAssetOcrName;

  /// No description provided for @featureAssetOcrDesc.
  ///
  /// In en, this message translates to:
  /// **'Recognize text on device and structure it'**
  String get featureAssetOcrDesc;

  /// No description provided for @featureAssetImportName.
  ///
  /// In en, this message translates to:
  /// **'Capture assets'**
  String get featureAssetImportName;

  /// No description provided for @featureAssetImportDesc.
  ///
  /// In en, this message translates to:
  /// **'Photograph cloud resources and import in bulk'**
  String get featureAssetImportDesc;

  /// No description provided for @featureTaskCategoriesName.
  ///
  /// In en, this message translates to:
  /// **'Task categories'**
  String get featureTaskCategoriesName;

  /// No description provided for @featureTaskCategoriesDesc.
  ///
  /// In en, this message translates to:
  /// **'Manage categories and default reminders'**
  String get featureTaskCategoriesDesc;

  /// No description provided for @featureNotificationHealthName.
  ///
  /// In en, this message translates to:
  /// **'Reminder health check'**
  String get featureNotificationHealthName;

  /// No description provided for @featureNotificationHealthDesc.
  ///
  /// In en, this message translates to:
  /// **'Permissions, exact alarms and schedule calibration'**
  String get featureNotificationHealthDesc;

  /// No description provided for @featureBusinessBackupName.
  ///
  /// In en, this message translates to:
  /// **'Backup and restore'**
  String get featureBusinessBackupName;

  /// No description provided for @featureBusinessBackupDesc.
  ///
  /// In en, this message translates to:
  /// **'Local encrypted backup with merge restore'**
  String get featureBusinessBackupDesc;

  /// No description provided for @featureMfaName.
  ///
  /// In en, this message translates to:
  /// **'Virtual MFA'**
  String get featureMfaName;

  /// No description provided for @featureMfaDesc.
  ///
  /// In en, this message translates to:
  /// **'Standard TOTP codes'**
  String get featureMfaDesc;

  /// No description provided for @featurePasswordGeneratorName.
  ///
  /// In en, this message translates to:
  /// **'Password generator'**
  String get featurePasswordGeneratorName;

  /// No description provided for @featurePasswordGeneratorDesc.
  ///
  /// In en, this message translates to:
  /// **'Cryptographically secure random passwords'**
  String get featurePasswordGeneratorDesc;

  /// No description provided for @featureHashName.
  ///
  /// In en, this message translates to:
  /// **'Hash calculator'**
  String get featureHashName;

  /// No description provided for @featureHashDesc.
  ///
  /// In en, this message translates to:
  /// **'MD5 / SHA1 / SHA256 / SHA512'**
  String get featureHashDesc;

  /// No description provided for @featureQrName.
  ///
  /// In en, this message translates to:
  /// **'QR code tools'**
  String get featureQrName;

  /// No description provided for @featureQrDesc.
  ///
  /// In en, this message translates to:
  /// **'Generate and scan QR codes on device'**
  String get featureQrDesc;

  /// No description provided for @featureSslName.
  ///
  /// In en, this message translates to:
  /// **'SSL certificate check'**
  String get featureSslName;

  /// No description provided for @featureSslDesc.
  ///
  /// In en, this message translates to:
  /// **'Expiry, domain match and trust chain'**
  String get featureSslDesc;

  /// No description provided for @featureDnsName.
  ///
  /// In en, this message translates to:
  /// **'DNS lookup'**
  String get featureDnsName;

  /// No description provided for @featureDnsDesc.
  ///
  /// In en, this message translates to:
  /// **'A / AAAA / CNAME / MX / TXT / NS'**
  String get featureDnsDesc;

  /// No description provided for @featureTcpName.
  ///
  /// In en, this message translates to:
  /// **'TCP port check'**
  String get featureTcpName;

  /// No description provided for @featureTcpDesc.
  ///
  /// In en, this message translates to:
  /// **'Reachability of a host and port'**
  String get featureTcpDesc;

  /// No description provided for @featureHttpName.
  ///
  /// In en, this message translates to:
  /// **'HTTP status check'**
  String get featureHttpName;

  /// No description provided for @featureHttpDesc.
  ///
  /// In en, this message translates to:
  /// **'Status code, response time and headers'**
  String get featureHttpDesc;

  /// No description provided for @featureSubnetName.
  ///
  /// In en, this message translates to:
  /// **'IP subnet calculator'**
  String get featureSubnetName;

  /// No description provided for @featureSubnetDesc.
  ///
  /// In en, this message translates to:
  /// **'IPv4 / CIDR ranges and usable hosts'**
  String get featureSubnetDesc;

  /// No description provided for @featureJsonName.
  ///
  /// In en, this message translates to:
  /// **'JSON formatter'**
  String get featureJsonName;

  /// No description provided for @featureJsonDesc.
  ///
  /// In en, this message translates to:
  /// **'Format, minify and validate'**
  String get featureJsonDesc;

  /// No description provided for @featureBase64Name.
  ///
  /// In en, this message translates to:
  /// **'Base64 codec'**
  String get featureBase64Name;

  /// No description provided for @featureBase64Desc.
  ///
  /// In en, this message translates to:
  /// **'Standard Base64 and Base64URL'**
  String get featureBase64Desc;

  /// No description provided for @featureUrlName.
  ///
  /// In en, this message translates to:
  /// **'URL codec'**
  String get featureUrlName;

  /// No description provided for @featureUrlDesc.
  ///
  /// In en, this message translates to:
  /// **'Whole URL and component modes'**
  String get featureUrlDesc;

  /// No description provided for @featureUuidName.
  ///
  /// In en, this message translates to:
  /// **'UUID generator'**
  String get featureUuidName;

  /// No description provided for @featureUuidDesc.
  ///
  /// In en, this message translates to:
  /// **'UUID v4, batch supported'**
  String get featureUuidDesc;

  /// No description provided for @featureTimestampName.
  ///
  /// In en, this message translates to:
  /// **'Timestamp converter'**
  String get featureTimestampName;

  /// No description provided for @featureTimestampDesc.
  ///
  /// In en, this message translates to:
  /// **'Seconds or milliseconds, local and UTC'**
  String get featureTimestampDesc;

  /// No description provided for @featureCronName.
  ///
  /// In en, this message translates to:
  /// **'Cron parser'**
  String get featureCronName;

  /// No description provided for @featureCronDesc.
  ///
  /// In en, this message translates to:
  /// **'Five-field expressions and next run time'**
  String get featureCronDesc;

  /// No description provided for @featureJwtName.
  ///
  /// In en, this message translates to:
  /// **'JWT decoder'**
  String get featureJwtName;

  /// No description provided for @featureJwtDesc.
  ///
  /// In en, this message translates to:
  /// **'Decode header and payload'**
  String get featureJwtDesc;

  /// No description provided for @featureRegexName.
  ///
  /// In en, this message translates to:
  /// **'Regex tester'**
  String get featureRegexName;

  /// No description provided for @featureRegexDesc.
  ///
  /// In en, this message translates to:
  /// **'Matches, capture groups and positions'**
  String get featureRegexDesc;

  /// No description provided for @categoryManageTitle.
  ///
  /// In en, this message translates to:
  /// **'Task category management'**
  String get categoryManageTitle;

  /// No description provided for @assetListTitle.
  ///
  /// In en, this message translates to:
  /// **'IT assets'**
  String get assetListTitle;

  /// No description provided for @aiSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'AI service configuration'**
  String get aiSettingsTitle;

  /// No description provided for @aiNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'AI service not configured'**
  String get aiNotConfigured;

  /// No description provided for @appAboutLine.
  ///
  /// In en, this message translates to:
  /// **'ToolBox · Order in work, method in life.'**
  String get appAboutLine;

  /// No description provided for @taskCategorySslCertificateName.
  ///
  /// In en, this message translates to:
  /// **'SSL Certificate Renewal'**
  String get taskCategorySslCertificateName;

  /// No description provided for @taskCategorySslCertificateDesc.
  ///
  /// In en, this message translates to:
  /// **'Issue, deploy and renew certificates'**
  String get taskCategorySslCertificateDesc;

  /// No description provided for @taskCategoryServerRenewalName.
  ///
  /// In en, this message translates to:
  /// **'Server Renewal'**
  String get taskCategoryServerRenewalName;

  /// No description provided for @taskCategoryServerRenewalDesc.
  ///
  /// In en, this message translates to:
  /// **'Cloud hosts, bare metal and bandwidth renewals'**
  String get taskCategoryServerRenewalDesc;

  /// No description provided for @taskCategoryDomainRenewalName.
  ///
  /// In en, this message translates to:
  /// **'Domain Renewal'**
  String get taskCategoryDomainRenewalName;

  /// No description provided for @taskCategoryDomainRenewalDesc.
  ///
  /// In en, this message translates to:
  /// **'Domain registration and renewal'**
  String get taskCategoryDomainRenewalDesc;

  /// No description provided for @taskCategoryCloudResourceRenewalName.
  ///
  /// In en, this message translates to:
  /// **'Cloud Resource Renewal'**
  String get taskCategoryCloudResourceRenewalName;

  /// No description provided for @taskCategoryCloudResourceRenewalDesc.
  ///
  /// In en, this message translates to:
  /// **'Object storage, databases, CDN and other resources'**
  String get taskCategoryCloudResourceRenewalDesc;

  /// No description provided for @taskCategorySoftwareLicenseRenewalName.
  ///
  /// In en, this message translates to:
  /// **'Software License Renewal'**
  String get taskCategorySoftwareLicenseRenewalName;

  /// No description provided for @taskCategorySoftwareLicenseRenewalDesc.
  ///
  /// In en, this message translates to:
  /// **'Commercial software and subscription renewals'**
  String get taskCategorySoftwareLicenseRenewalDesc;

  /// No description provided for @taskCategoryServerInspectionName.
  ///
  /// In en, this message translates to:
  /// **'Server Inspection'**
  String get taskCategoryServerInspectionName;

  /// No description provided for @taskCategoryServerInspectionDesc.
  ///
  /// In en, this message translates to:
  /// **'Log in and check status and resource usage'**
  String get taskCategoryServerInspectionDesc;

  /// No description provided for @taskCategoryDatabaseInspectionName.
  ///
  /// In en, this message translates to:
  /// **'Database Inspection'**
  String get taskCategoryDatabaseInspectionName;

  /// No description provided for @taskCategoryDatabaseInspectionDesc.
  ///
  /// In en, this message translates to:
  /// **'Connections, slow queries and replication status'**
  String get taskCategoryDatabaseInspectionDesc;

  /// No description provided for @taskCategoryDataBackupCheckName.
  ///
  /// In en, this message translates to:
  /// **'Backup Verification'**
  String get taskCategoryDataBackupCheckName;

  /// No description provided for @taskCategoryDataBackupCheckDesc.
  ///
  /// In en, this message translates to:
  /// **'Confirm backup jobs succeeded and files are readable'**
  String get taskCategoryDataBackupCheckDesc;

  /// No description provided for @taskCategoryDataRestoreDrillName.
  ///
  /// In en, this message translates to:
  /// **'Restore Drill'**
  String get taskCategoryDataRestoreDrillName;

  /// No description provided for @taskCategoryDataRestoreDrillDesc.
  ///
  /// In en, this message translates to:
  /// **'Verify restorability in an isolated environment'**
  String get taskCategoryDataRestoreDrillDesc;

  /// No description provided for @taskCategorySystemPatchName.
  ///
  /// In en, this message translates to:
  /// **'System Updates and Patching'**
  String get taskCategorySystemPatchName;

  /// No description provided for @taskCategorySystemPatchDesc.
  ///
  /// In en, this message translates to:
  /// **'Operating system and middleware security patches'**
  String get taskCategorySystemPatchDesc;

  /// No description provided for @taskCategorySecurityScanName.
  ///
  /// In en, this message translates to:
  /// **'Security Vulnerability Scan'**
  String get taskCategorySecurityScanName;

  /// No description provided for @taskCategorySecurityScanDesc.
  ///
  /// In en, this message translates to:
  /// **'Host, application and dependency vulnerability scanning'**
  String get taskCategorySecurityScanDesc;

  /// No description provided for @taskCategoryAccountPermissionAuditName.
  ///
  /// In en, this message translates to:
  /// **'Account and Permission Audit'**
  String get taskCategoryAccountPermissionAuditName;

  /// No description provided for @taskCategoryAccountPermissionAuditDesc.
  ///
  /// In en, this message translates to:
  /// **'Account inventory and least-privilege review'**
  String get taskCategoryAccountPermissionAuditDesc;

  /// No description provided for @taskCategoryCredentialRotationName.
  ///
  /// In en, this message translates to:
  /// **'Key and Credential Rotation'**
  String get taskCategoryCredentialRotationName;

  /// No description provided for @taskCategoryCredentialRotationDesc.
  ///
  /// In en, this message translates to:
  /// **'Rotate API keys, access keys and private keys'**
  String get taskCategoryCredentialRotationDesc;

  /// No description provided for @taskCategoryLogDiskCleanupName.
  ///
  /// In en, this message translates to:
  /// **'Log and Disk Cleanup'**
  String get taskCategoryLogDiskCleanupName;

  /// No description provided for @taskCategoryLogDiskCleanupDesc.
  ///
  /// In en, this message translates to:
  /// **'Archive logs, clear temp files and check disk usage'**
  String get taskCategoryLogDiskCleanupDesc;

  /// No description provided for @taskCategoryNetworkDeviceInspectionName.
  ///
  /// In en, this message translates to:
  /// **'Network and Device Inspection'**
  String get taskCategoryNetworkDeviceInspectionName;

  /// No description provided for @taskCategoryNetworkDeviceInspectionDesc.
  ///
  /// In en, this message translates to:
  /// **'Switches, firewalls and link status'**
  String get taskCategoryNetworkDeviceInspectionDesc;

  /// No description provided for @taskCategoryAppHealthCheckName.
  ///
  /// In en, this message translates to:
  /// **'Application Health Check'**
  String get taskCategoryAppHealthCheckName;

  /// No description provided for @taskCategoryAppHealthCheckDesc.
  ///
  /// In en, this message translates to:
  /// **'Core APIs and dependency availability'**
  String get taskCategoryAppHealthCheckDesc;

  /// No description provided for @taskCategoryPerformanceCapacityCheckName.
  ///
  /// In en, this message translates to:
  /// **'Performance and Capacity Review'**
  String get taskCategoryPerformanceCapacityCheckName;

  /// No description provided for @taskCategoryPerformanceCapacityCheckDesc.
  ///
  /// In en, this message translates to:
  /// **'CPU, memory and storage trends'**
  String get taskCategoryPerformanceCapacityCheckDesc;

  /// No description provided for @taskCategoryDisasterRecoveryDrillName.
  ///
  /// In en, this message translates to:
  /// **'Disaster Recovery Drill'**
  String get taskCategoryDisasterRecoveryDrillName;

  /// No description provided for @taskCategoryDisasterRecoveryDrillDesc.
  ///
  /// In en, this message translates to:
  /// **'Failover drills and emergency plan validation'**
  String get taskCategoryDisasterRecoveryDrillDesc;

  /// No description provided for @taskCategoryOtherName.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get taskCategoryOtherName;

  /// No description provided for @taskCategoryOtherDesc.
  ///
  /// In en, this message translates to:
  /// **'Uncategorized operations tasks'**
  String get taskCategoryOtherDesc;

  /// No description provided for @weekdayMonday.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get weekdayMonday;

  /// No description provided for @weekdayMondayShort.
  ///
  /// In en, this message translates to:
  /// **'Mon'**
  String get weekdayMondayShort;

  /// No description provided for @weekdayTuesday.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get weekdayTuesday;

  /// No description provided for @weekdayTuesdayShort.
  ///
  /// In en, this message translates to:
  /// **'Tue'**
  String get weekdayTuesdayShort;

  /// No description provided for @weekdayWednesday.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get weekdayWednesday;

  /// No description provided for @weekdayWednesdayShort.
  ///
  /// In en, this message translates to:
  /// **'Wed'**
  String get weekdayWednesdayShort;

  /// No description provided for @weekdayThursday.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get weekdayThursday;

  /// No description provided for @weekdayThursdayShort.
  ///
  /// In en, this message translates to:
  /// **'Thu'**
  String get weekdayThursdayShort;

  /// No description provided for @weekdayFriday.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get weekdayFriday;

  /// No description provided for @weekdayFridayShort.
  ///
  /// In en, this message translates to:
  /// **'Fri'**
  String get weekdayFridayShort;

  /// No description provided for @weekdaySaturday.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get weekdaySaturday;

  /// No description provided for @weekdaySaturdayShort.
  ///
  /// In en, this message translates to:
  /// **'Sat'**
  String get weekdaySaturdayShort;

  /// No description provided for @weekdaySunday.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get weekdaySunday;

  /// No description provided for @weekdaySundayShort.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get weekdaySundayShort;

  /// No description provided for @relativeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get relativeToday;

  /// No description provided for @relativeYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get relativeYesterday;

  /// No description provided for @relativeTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get relativeTomorrow;

  /// No description provided for @relativeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get relativeJustNow;

  /// No description provided for @relativeOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue {duration}'**
  String relativeOverdue(String duration);

  /// No description provided for @relativeAfter.
  ///
  /// In en, this message translates to:
  /// **'in {duration}'**
  String relativeAfter(String duration);

  /// No description provided for @durationLessThanMinute.
  ///
  /// In en, this message translates to:
  /// **'less than a minute'**
  String get durationLessThanMinute;

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String durationMinutes(int count);

  /// No description provided for @durationHours.
  ///
  /// In en, this message translates to:
  /// **'{count} h'**
  String durationHours(int count);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationDays.
  ///
  /// In en, this message translates to:
  /// **'{count} d'**
  String durationDays(int count);

  /// No description provided for @durationDaysHours.
  ///
  /// In en, this message translates to:
  /// **'{days} d {hours} h'**
  String durationDaysHours(int days, int hours);

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @commonLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get commonLoadMore;

  /// No description provided for @commonExpandAll.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get commonExpandAll;

  /// No description provided for @commonCollapseAll.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get commonCollapseAll;

  /// No description provided for @commonCheck.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get commonCheck;

  /// No description provided for @pendingTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending tasks'**
  String get pendingTasksTitle;

  /// No description provided for @pendingLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading tasks…'**
  String get pendingLoading;

  /// No description provided for @pendingEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No pending tasks'**
  String get pendingEmptyTitle;

  /// No description provided for @pendingEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Tap the button in the bottom right corner to create your first task'**
  String get pendingEmptyMessage;

  /// No description provided for @taskAddTask.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get taskAddTask;

  /// No description provided for @taskTodayPending.
  ///
  /// In en, this message translates to:
  /// **'Pending today'**
  String get taskTodayPending;

  /// No description provided for @taskOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get taskOverdue;

  /// No description provided for @taskAllOpen.
  ///
  /// In en, this message translates to:
  /// **'All pending'**
  String get taskAllOpen;

  /// No description provided for @taskSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get taskSchedule;

  /// No description provided for @taskItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count} tasks'**
  String taskItemCount(int count);

  /// No description provided for @taskOverdueCount.
  ///
  /// In en, this message translates to:
  /// **'Overdue {count}'**
  String taskOverdueCount(int count);

  /// No description provided for @notificationDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off, reminders may not arrive'**
  String get notificationDenied;

  /// No description provided for @notificationDeniedAction.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get notificationDeniedAction;

  /// No description provided for @notificationExactAction.
  ///
  /// In en, this message translates to:
  /// **'Allow exact alarms'**
  String get notificationExactAction;

  /// No description provided for @taskMarkComplete.
  ///
  /// In en, this message translates to:
  /// **'Mark as completed'**
  String get taskMarkComplete;

  /// No description provided for @taskCompleteAndGenerate.
  ///
  /// In en, this message translates to:
  /// **'Complete and create next task'**
  String get taskCompleteAndGenerate;

  /// No description provided for @taskGenerateNext.
  ///
  /// In en, this message translates to:
  /// **'Create next task'**
  String get taskGenerateNext;

  /// No description provided for @taskExpiresAt.
  ///
  /// In en, this message translates to:
  /// **'Expires {date}'**
  String taskExpiresAt(String date);

  /// No description provided for @taskCompletedAt.
  ///
  /// In en, this message translates to:
  /// **'Completed {date}'**
  String taskCompletedAt(String date);

  /// No description provided for @taskHandleTitle.
  ///
  /// In en, this message translates to:
  /// **'Handle task'**
  String get taskHandleTitle;

  /// No description provided for @taskOnlyComplete.
  ///
  /// In en, this message translates to:
  /// **'Mark as completed only'**
  String get taskOnlyComplete;

  /// No description provided for @taskOnlyCompleteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ends this task without creating a new one'**
  String get taskOnlyCompleteSubtitle;

  /// No description provided for @taskCompleteAndGenerateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Schedules the next reminder using the category policy'**
  String get taskCompleteAndGenerateSubtitle;

  /// No description provided for @taskGeneratedNext.
  ///
  /// In en, this message translates to:
  /// **'Next task created, reminder at {time}.'**
  String taskGeneratedNext(String time);

  /// No description provided for @taskCancelMessage.
  ///
  /// In en, this message translates to:
  /// **'After cancelling, this task will no longer remind you and will not count as completed.'**
  String get taskCancelMessage;

  /// No description provided for @taskDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'Deleting cancels all pending reminders and stops future occurrences. Completed history is kept.'**
  String get taskDeleteMessage;

  /// No description provided for @commonCancelDone.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get commonCancelDone;

  /// No description provided for @taskDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete task'**
  String get taskDeleteConfirmTitle;

  /// No description provided for @taskCancelConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel this task'**
  String get taskCancelConfirmTitle;

  /// No description provided for @taskStopRepeatConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop repeating'**
  String get taskStopRepeatConfirmTitle;

  /// No description provided for @snoozeTitle.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get snoozeTitle;

  /// No description provided for @taskCancelThis.
  ///
  /// In en, this message translates to:
  /// **'Cancel this task'**
  String get taskCancelThis;

  /// No description provided for @taskStopRepeat.
  ///
  /// In en, this message translates to:
  /// **'Stop repeating'**
  String get taskStopRepeat;

  /// No description provided for @snoozedMessage.
  ///
  /// In en, this message translates to:
  /// **'Snoozed'**
  String get snoozedMessage;

  /// No description provided for @taskCancelled.
  ///
  /// In en, this message translates to:
  /// **'Task cancelled'**
  String get taskCancelled;

  /// No description provided for @taskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Task deleted'**
  String get taskDeleted;

  /// No description provided for @repeatStopped.
  ///
  /// In en, this message translates to:
  /// **'Repeating stopped'**
  String get repeatStopped;

  /// No description provided for @stopRepeat.
  ///
  /// In en, this message translates to:
  /// **'Stop repeating'**
  String get stopRepeat;

  /// No description provided for @stopRepeatConfirm.
  ///
  /// In en, this message translates to:
  /// **'New occurrences will no longer be created. Existing pending tasks can still be handled.'**
  String get stopRepeatConfirm;

  /// No description provided for @snoozeDescription.
  ///
  /// In en, this message translates to:
  /// **'Snoozing only affects this reminder; the repeat rule stays unchanged.'**
  String get snoozeDescription;

  /// No description provided for @commonSnooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get commonSnooze;

  /// No description provided for @taskCompleted.
  ///
  /// In en, this message translates to:
  /// **'Marked as completed'**
  String get taskCompleted;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
