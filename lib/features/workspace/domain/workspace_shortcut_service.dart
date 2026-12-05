import '../../../core/constants/app_constants.dart';
import '../../../core/registry/feature_descriptor.dart';
import '../../../core/registry/feature_registry.dart';
import '../../../core/services/app_settings_service.dart';
import 'tool_preference_service.dart';

/// 工作页「我的工具」业务服务。
///
/// 唯一事实来源是 `tool_favorites`（模块 ID + 排序），模块本身的名称、图标与路由
/// 仍由 [FeatureRegistry] 提供，不复制到数据库。
///
/// 默认入口只初始化一次：
/// - 已有收藏的老用户直接继承，不会被默认入口覆盖；
/// - 用户主动清空全部入口后，`workspace.shortcuts_initialized` 仍为 true，
///   下次启动不会再次写入默认入口；
/// - 数据库写入成功后才记录初始化标记，中途异常不会留下半成品状态。
class WorkspaceShortcutService {
  WorkspaceShortcutService({
    required ToolPreferenceService preferences,
    required AppSettingsService settings,
  }) : _preferences = preferences,
       _settings = settings;

  final ToolPreferenceService _preferences;
  final AppSettingsService _settings;

  /// 首次配置工作页时的默认入口（按展示顺序）。
  ///
  /// 未注册、已停用或不支持收藏的模块会在初始化时被过滤，不会生成无效入口。
  static const List<String> defaultModuleIds = <String>[
    FeatureRegistry.assetList,
    FeatureRegistry.allTasks,
    FeatureRegistry.assetOcr,
    FeatureRegistry.mfaAuthenticator,
    FeatureRegistry.sslCheck,
    FeatureRegistry.notificationHealth,
  ];

  /// 我的工具（按用户排序）。
  Future<List<FeatureEntry>> shortcuts() => _preferences.favorites();

  /// 全部可用工具（更多工具页使用，含分组与已添加状态）。
  Future<List<FeatureEntry>> catalog() async {
    final entries = await _preferences.entries();
    return entries
        .where((entry) => entry.descriptor.isEnabled)
        .toList(growable: false);
  }

  /// 添加到工作页；返回 `true` 表示新增，`false` 表示已存在。
  Future<bool> add(String moduleId) => _preferences.addFavorite(moduleId);

  /// 从工作页移除入口；只删除收藏关系，不删除该工具的业务数据。
  Future<bool> remove(String moduleId) => _preferences.removeFavorite(moduleId);

  /// 调整顺序（单事务写入）。
  Future<void> reorder(List<String> moduleIds) =>
      _preferences.reorderFavorites(moduleIds);

  /// 恢复默认布局：清除排序与隐藏偏好后写入默认入口。
  Future<void> resetToDefaults() async {
    await _preferences.resetLayout();
    await _preferences.setFavorites(_resolvedDefaults());
    await _settings.setWorkspaceShortcutsInitialized(true);
  }

  /// 是否需要提示用户精简入口数量。
  Future<bool> shouldSuggestTrim() async {
    final items = await shortcuts();
    return items.length > AppConstants.workspaceShortcutHintThreshold;
  }

  /// 一次性初始化默认入口。
  ///
  /// 返回 `true` 表示本次真正写入了默认入口。
  Future<bool> ensureInitialized() async {
    if (_settings.workspaceShortcutsInitialized) return false;

    final existing = await _preferences.favoriteIds();
    if (existing.isNotEmpty) {
      // 老用户已有自己的常用工具，直接继承，不做任何覆盖。
      await _settings.setWorkspaceShortcutsInitialized(true);
      return false;
    }

    final defaults = _resolvedDefaults();
    if (defaults.isEmpty) {
      await _settings.setWorkspaceShortcutsInitialized(true);
      return false;
    }
    // 先落库，成功后再记录初始化标记；写入失败时不写标记，下次启动可重试。
    await _preferences.setFavorites(defaults);
    await _settings.setWorkspaceShortcutsInitialized(true);
    return true;
  }

  /// 过滤出真实存在且可用的默认入口模块。
  List<String> _resolvedDefaults() {
    final result = <String>[];
    for (final moduleId in defaultModuleIds) {
      final descriptor = FeatureRegistry.find(moduleId);
      if (descriptor == null) continue;
      if (!descriptor.isEnabled) continue;
      if (!descriptor.supportsFavorite) continue;
      if (!result.contains(moduleId)) result.add(moduleId);
    }
    return result;
  }
}
