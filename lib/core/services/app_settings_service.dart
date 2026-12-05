import '../constants/app_constants.dart';
import '../constants/storage_keys.dart';
import 'storage_service.dart';

/// 知识库布局模式。
enum KnowledgeLayoutMode {
  category('category', '分类宫格'),
  list('list', '列表模式');

  const KnowledgeLayoutMode(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeLayoutMode fromWire(String? value) => KnowledgeLayoutMode
      .values
      .firstWhere((item) => item.wire == value, orElse: () => category);
}

/// 知识库默认排序。
enum KnowledgeSort {
  updatedDesc('updated_desc', '最近更新'),
  createdDesc('created_desc', '最近创建'),
  viewedDesc('viewed_desc', '最近阅读'),
  titleAsc('title_asc', '标题');

  const KnowledgeSort(this.wire, this.label);

  final String wire;
  final String label;

  static KnowledgeSort fromWire(String? value) => KnowledgeSort.values
      .firstWhere((item) => item.wire == value, orElse: () => updatedDesc);
}

/// 非敏感应用配置访问层。
///
/// 这里只保存普通偏好；MFA 密钥、解锁会话、备份密码等一律不允许写入。
class AppSettingsService {
  AppSettingsService(this._storage);

  final StorageService _storage;

  bool get workspaceShowOverview =>
      _storage.getBool(StorageKeys.workspaceShowOverview) ?? true;

  bool get workspaceShowRecentTools =>
      _storage.getBool(StorageKeys.workspaceShowRecentTools) ?? true;

  bool get workspaceShowFavorites =>
      _storage.getBool(StorageKeys.workspaceShowFavorites) ?? true;

  Future<void> setWorkspaceShowOverview(bool value) =>
      _storage.setBool(StorageKeys.workspaceShowOverview, value);

  Future<void> setWorkspaceShowRecentTools(bool value) =>
      _storage.setBool(StorageKeys.workspaceShowRecentTools, value);

  Future<void> setWorkspaceShowFavorites(bool value) =>
      _storage.setBool(StorageKeys.workspaceShowFavorites, value);

  /// 常用工具是否已完成一次性默认初始化。
  bool get workspaceShortcutsInitialized =>
      _storage.getBool(StorageKeys.workspaceShortcutsInitialized) ?? false;

  Future<void> setWorkspaceShortcutsInitialized(bool value) =>
      _storage.setBool(StorageKeys.workspaceShortcutsInitialized, value);

  // ------------------------------------------------------------ 导航

  /// 默认启动 Tab（稳定标识，见 `AppTabId`）。
  String get navigationDefaultTab =>
      _storage.getString(StorageKeys.navigationDefaultTab) ?? 'tasks';

  Future<void> setNavigationDefaultTab(String tabId) =>
      _storage.setString(StorageKeys.navigationDefaultTab, tabId);

  // ------------------------------------------------------------ 知识库

  KnowledgeLayoutMode get knowledgeLayoutMode => KnowledgeLayoutMode.fromWire(
    _storage.getString(StorageKeys.knowledgeLayoutMode),
  );

  Future<void> setKnowledgeLayoutMode(KnowledgeLayoutMode mode) =>
      _storage.setString(StorageKeys.knowledgeLayoutMode, mode.wire);

  KnowledgeSort get knowledgeDefaultSort => KnowledgeSort.fromWire(
    _storage.getString(StorageKeys.knowledgeDefaultSort),
  );

  Future<void> setKnowledgeDefaultSort(KnowledgeSort sort) =>
      _storage.setString(StorageKeys.knowledgeDefaultSort, sort.wire);

  int get knowledgePageSize =>
      _storage.getInt(StorageKeys.knowledgePageSize) ??
      AppConstants.knowledgePageSize;

  int get knowledgeAutoSaveSeconds =>
      _storage.getInt(StorageKeys.knowledgeAutoSaveSeconds) ??
      AppConstants.knowledgeAutoSaveSeconds;

  int get knowledgeVersionRetention =>
      _storage.getInt(StorageKeys.knowledgeVersionRetention) ??
      AppConstants.defaultKnowledgeVersionRetention;

  Future<void> setKnowledgeVersionRetention(int value) =>
      _storage.setInt(StorageKeys.knowledgeVersionRetention, value);

  bool get knowledgeAiAccessDefault =>
      _storage.getBool(StorageKeys.knowledgeAiAccessDefault) ?? false;

  int get knowledgeMaxAttachmentBytes =>
      _storage.getInt(StorageKeys.knowledgeMaxAttachmentBytes) ??
      AppConstants.maxKnowledgeAttachmentBytes;

  /// 首页最近编辑文档数量（默认 5，限制在 1~20 之间）。
  int get knowledgeHomeRecentLimit =>
      (_storage.getInt(StorageKeys.knowledgeHomeRecentLimit) ??
              AppConstants.knowledgeHomeRecentLimit)
          .clamp(1, 20);

  Future<void> setKnowledgeHomeRecentLimit(int value) =>
      _storage.setInt(StorageKeys.knowledgeHomeRecentLimit, value.clamp(1, 20));

  /// 全部分类页默认折叠。
  bool get knowledgeCategoryDefaultExpanded =>
      _storage.getBool(StorageKeys.knowledgeCategoryDefaultExpanded) ?? false;

  Future<void> setKnowledgeCategoryDefaultExpanded(bool value) =>
      _storage.setBool(StorageKeys.knowledgeCategoryDefaultExpanded, value);

  /// 常用分类是否已完成一次性默认初始化。
  bool get knowledgeShortcutsInitialized =>
      _storage.getBool(StorageKeys.knowledgeShortcutsInitialized) ?? false;

  Future<void> setKnowledgeShortcutsInitialized(bool value) =>
      _storage.setBool(StorageKeys.knowledgeShortcutsInitialized, value);

  // ------------------------------------------------------------ AI 悬浮

  bool get aiFloatingEnabled =>
      _storage.getBool(StorageKeys.aiFloatingEnabled) ?? true;

  Future<void> setAiFloatingEnabled(bool value) =>
      _storage.setBool(StorageKeys.aiFloatingEnabled, value);

  /// 悬浮按钮位置使用 0~1 相对比例，避免不同屏幕尺寸下移出可视区域。
  double get aiFloatingX =>
      (_storage.getDouble(StorageKeys.aiFloatingPositionX) ?? 1.0).clamp(
        0.0,
        1.0,
      );

  double get aiFloatingY =>
      (_storage.getDouble(StorageKeys.aiFloatingPositionY) ?? 0.8).clamp(
        0.0,
        1.0,
      );

  Future<void> setAiFloatingPosition(double x, double y) async {
    await _storage.setDouble(
      StorageKeys.aiFloatingPositionX,
      x.clamp(0.0, 1.0),
    );
    await _storage.setDouble(
      StorageKeys.aiFloatingPositionY,
      y.clamp(0.0, 1.0),
    );
  }

  bool get aiFloatingSnapEdge =>
      _storage.getBool(StorageKeys.aiFloatingSnapEdge) ?? true;

  double get aiPanelHeightRatio =>
      (_storage.getDouble(StorageKeys.aiPanelHeightRatio) ?? 0.75).clamp(
        0.4,
        1.0,
      );

  Future<void> setAiPanelHeightRatio(double ratio) =>
      _storage.setDouble(StorageKeys.aiPanelHeightRatio, ratio.clamp(0.4, 1.0));

  // ------------------------------------------------------------ MFA

  bool get mfaMaskCodes => _storage.getBool(StorageKeys.mfaMaskCodes) ?? true;

  Future<void> setMfaMaskCodes(bool value) =>
      _storage.setBool(StorageKeys.mfaMaskCodes, value);

  bool get mfaLockOnBackground =>
      _storage.getBool(StorageKeys.mfaLockOnBackground) ?? true;

  Future<void> setMfaLockOnBackground(bool value) =>
      _storage.setBool(StorageKeys.mfaLockOnBackground, value);

  int get mfaIdleLockSeconds =>
      _storage.getInt(StorageKeys.mfaIdleLockSeconds) ??
      AppConstants.mfaDefaultIdleLockSeconds;

  Future<void> setMfaIdleLockSeconds(int seconds) =>
      _storage.setInt(StorageKeys.mfaIdleLockSeconds, seconds);

  int get mfaClipboardClearSeconds =>
      _storage.getInt(StorageKeys.mfaClipboardClearSeconds) ??
      AppConstants.mfaDefaultClipboardClearSeconds;

  Future<void> setMfaClipboardClearSeconds(int seconds) =>
      _storage.setInt(StorageKeys.mfaClipboardClearSeconds, seconds);

  // ------------------------------------------------------------ 网络与 SSL

  bool get networkSaveHistory =>
      _storage.getBool(StorageKeys.networkSaveHistory) ?? false;

  Future<void> setNetworkSaveHistory(bool value) =>
      _storage.setBool(StorageKeys.networkSaveHistory, value);

  int get networkHistoryRetentionDays =>
      _storage.getInt(StorageKeys.networkHistoryRetentionDays) ??
      AppConstants.networkHistoryRetentionDays;

  int get sslDefaultPort =>
      _storage.getInt(StorageKeys.sslDefaultPort) ??
      AppConstants.sslDefaultPort;

  int get sslDefaultReminderDays =>
      _storage.getInt(StorageKeys.sslDefaultReminderDays) ??
      AppConstants.sslDefaultReminderDays;

  Future<void> setSslDefaultReminderDays(int days) =>
      _storage.setInt(StorageKeys.sslDefaultReminderDays, days);

  int get sslConnectTimeoutSeconds =>
      _storage.getInt(StorageKeys.sslConnectTimeoutSeconds) ??
      AppConstants.sslDefaultTimeoutSeconds;

  // ------------------------------------------------------------ 备份

  bool get backupReminderEnabled =>
      _storage.getBool(StorageKeys.backupReminderEnabled) ?? false;

  int get backupReminderIntervalDays =>
      _storage.getInt(StorageKeys.backupReminderIntervalDays) ?? 30;

  // ------------------------------------------------------------ 工具统计

  bool get toolUsageStatsEnabled =>
      _storage.getBool(StorageKeys.toolUsageStatsEnabled) ?? true;

  Future<void> setToolUsageStatsEnabled(bool value) =>
      _storage.setBool(StorageKeys.toolUsageStatsEnabled, value);
}
