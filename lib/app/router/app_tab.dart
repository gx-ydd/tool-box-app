import '../../l10n/generated/app_localizations.dart';
import 'route_path.dart';

/// 底部导航 Tab 的稳定标识。
///
/// 业务逻辑（通知跳转、默认启动、深链、AI 悬浮宿主）一律使用 [id] 或枚举值，
/// 不再硬编码数字下标；未来再次调整 Tab 顺序时，只需修改本枚举的声明顺序，
/// 页面分支映射由 [AppRouter] 按 [location] 生成，不会出现「图标换了但页面没换」。
enum AppTabId {
  /// 待办：当前待处理任务。
  tasks('tasks', RoutePath.pending),

  /// 工作：用户添加的常用工具。
  workspace('workspace', RoutePath.workspace),

  /// 知识库：用户添加的常用知识分类。
  knowledge('knowledge', RoutePath.knowledge);

  const AppTabId(this.id, this.location);

  /// 稳定业务标识，持久化配置与深链使用该值。
  final String id;

  /// 该 Tab 分支的初始路由。
  final String location;

  /// 底部导航文案（按当前语言解析，不作为业务标识）。
  String labelOf(AppLocalizations l10n) {
    switch (this) {
      case AppTabId.tasks:
        return l10n.navTasks;
      case AppTabId.workspace:
        return l10n.navWorkspace;
      case AppTabId.knowledge:
        return l10n.navKnowledge;
    }
  }

  /// 默认启动 Tab（V3.3.0 起进入待办）。
  static const AppTabId defaultTab = AppTabId.tasks;

  /// 底部导航下标（不要命名为 `index`，会与 Enum.index 冲突）。
  int get tabIndex => AppTabId.values.indexOf(this);

  /// 按持久化标识还原，缺省回落到默认 Tab。
  static AppTabId fromId(String? id) {
    for (final tab in AppTabId.values) {
      if (tab.id == id) return tab;
    }
    return defaultTab;
  }

  /// 按下标还原；越界时回落到默认 Tab，避免脏配置导致启动崩溃。
  static AppTabId fromIndex(int index) {
    if (index < 0 || index >= AppTabId.values.length) return defaultTab;
    return AppTabId.values[index];
  }
}
