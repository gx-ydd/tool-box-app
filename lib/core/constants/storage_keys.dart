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
}
