/// 本地存储键名集中管理。
class StorageKeys {
  StorageKeys._();

  static const String themeMode = 'settings.theme_mode';

  /// 应用语言偏好（V3.4.0）：`system` / `zh` / `en`。
  ///
  /// 只保存稳定标识，不保存显示名称，切换语言不会影响其它配置。
  static const String appLocale = 'app.locale';

  static const String aiConfig = 'ai.config';
  static const String aiApiKey = 'ai.api_key';
  static const String aiPrivacyAccepted = 'ai.privacy_accepted';

  /// 最近一次通知对账时间（UTC 毫秒），健康检查页展示。
  static const String notificationLastReconcileAt =
      'notification.last_reconcile_at';

  /// 最近一次通知对账结果摘要（成功/失败计数）。
  static const String notificationLastReconcileSummary =
      'notification.last_reconcile_summary';

  /// 最近一次注册通知时使用的界面语言。
  ///
  /// 语言切换后，系统里已注册的未来通知仍然是旧语言（通知正文由系统侧渲染，
  /// 无法改写），因此对账发现该标记与当前语言不一致时会重新注册一轮。
  static const String notificationLocaleTag = 'notification.locale_tag';

  // ------------------------------------------------------------ 工作页

  static const String workspaceShowOverview = 'workspace.show_overview';
  static const String workspaceShowRecentTools = 'workspace.show_recent_tools';
  static const String workspaceShowFavorites = 'workspace.show_favorites';
  static const String workspaceLayoutMode = 'workspace.layout_mode';

  /// 常用工具是否已完成一次性默认初始化（V3.3.0）。
  ///
  /// 一旦置为 true，即使清空全部常用工具也不会再次写入默认入口。
  static const String workspaceShortcutsInitialized =
      'workspace.shortcuts_initialized';

  // ------------------------------------------------------------ 知识库

  static const String knowledgeLayoutMode = 'knowledge.layout_mode';
  static const String knowledgeDefaultSort = 'knowledge.default_sort';
  static const String knowledgePageSize = 'knowledge.page_size';
  static const String knowledgeAutoSaveSeconds = 'knowledge.auto_save_seconds';
  static const String knowledgeVersionRetention = 'knowledge.version_retention';
  static const String knowledgeAiAccessDefault = 'knowledge.ai_access_default';
  static const String knowledgeMaxAttachmentBytes =
      'knowledge.max_attachment_bytes';

  /// 首页最近编辑文档数量（V3.3.0）。
  static const String knowledgeHomeRecentLimit = 'knowledge.home_recent_limit';

  /// 全部分类页默认折叠（V3.3.0）。
  static const String knowledgeCategoryDefaultExpanded =
      'knowledge.category_default_expanded';

  /// 常用分类是否已完成一次性默认初始化（V3.3.0）。
  static const String knowledgeShortcutsInitialized =
      'knowledge.shortcuts_initialized';

  // ------------------------------------------------------------ 导航

  /// 默认启动 Tab 的稳定标识（tasks / workspace / knowledge）。
  static const String navigationDefaultTab = 'navigation.default_tab';

  // ------------------------------------------------------------ 全局 AI 悬浮

  static const String aiFloatingEnabled = 'ai.floating_enabled';
  static const String aiFloatingPositionX = 'ai.floating_position_x';
  static const String aiFloatingPositionY = 'ai.floating_position_y';
  static const String aiFloatingSnapEdge = 'ai.floating_snap_edge';
  static const String aiPanelHeightRatio = 'ai.panel_height_ratio';

  // ------------------------------------------------------------ MFA

  static const String mfaMaskCodes = 'mfa.mask_codes';
  static const String mfaLockOnBackground = 'mfa.lock_on_background';
  static const String mfaIdleLockSeconds = 'mfa.idle_lock_seconds';
  static const String mfaClipboardClearSeconds = 'mfa.clipboard_clear_seconds';

  // ------------------------------------------------------------ 网络与 SSL

  static const String networkSaveHistory = 'network.save_history';
  static const String networkHistoryRetentionDays =
      'network.history_retention_days';
  static const String sslDefaultPort = 'ssl.default_port';
  static const String sslDefaultReminderDays = 'ssl.default_reminder_days';
  static const String sslConnectTimeoutSeconds = 'ssl.connect_timeout_seconds';

  // ------------------------------------------------------------ 备份

  static const String backupReminderEnabled = 'backup.reminder_enabled';
  static const String backupReminderIntervalDays =
      'backup.reminder_interval_days';

  /// 敏感功能是否记录使用统计（只统计次数，从不记录输入内容）。
  static const String toolUsageStatsEnabled = 'tool.usage_stats_enabled';
}
