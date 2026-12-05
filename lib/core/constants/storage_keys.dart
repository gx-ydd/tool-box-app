/// 本地存储键名集中管理。
class StorageKeys {
  StorageKeys._();

  static const String themeMode = 'settings.theme_mode';
  static const String aiConfig = 'ai.config';
  static const String aiApiKey = 'ai.api_key';
  static const String aiPrivacyAccepted = 'ai.privacy_accepted';

  /// 最近一次通知对账时间（UTC 毫秒），健康检查页展示。
  static const String notificationLastReconcileAt =
      'notification.last_reconcile_at';

  /// 最近一次通知对账结果摘要（成功/失败计数）。
  static const String notificationLastReconcileSummary =
      'notification.last_reconcile_summary';

  // ------------------------------------------------------------ 工作台

  static const String workspaceShowOverview = 'workspace.show_overview';
  static const String workspaceShowRecentTools = 'workspace.show_recent_tools';
  static const String workspaceShowFavorites = 'workspace.show_favorites';
  static const String workspaceLayoutMode = 'workspace.layout_mode';

  // ------------------------------------------------------------ 知识库

  static const String knowledgeLayoutMode = 'knowledge.layout_mode';
  static const String knowledgeDefaultSort = 'knowledge.default_sort';
  static const String knowledgePageSize = 'knowledge.page_size';
  static const String knowledgeAutoSaveSeconds = 'knowledge.auto_save_seconds';
  static const String knowledgeVersionRetention = 'knowledge.version_retention';
  static const String knowledgeAiAccessDefault = 'knowledge.ai_access_default';
  static const String knowledgeMaxAttachmentBytes =
      'knowledge.max_attachment_bytes';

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
