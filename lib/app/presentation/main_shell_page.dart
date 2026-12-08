import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/l10n_context.dart';
import '../../features/ai_assistant/presentation/providers/ai_panel_provider.dart';
import '../providers/app_providers.dart';
import '../router/app_tab.dart';
import '../shell/ai_floating_overlay.dart';

/// 主框架：底部三个 Tab（待办 / 工作 / 知识库）。
///
/// 使用 `StatefulShellRoute.indexedStack` 保留各 Tab 的导航栈、滚动位置与筛选状态；
/// 全局 AI 助手以悬浮入口叠加在内容之上，不占用底部 Tab。
/// Tab 顺序与页面的对应关系由 [AppTabId] 决定，避免硬编码下标错位。
class MainShellPage extends ConsumerStatefulWidget {
  const MainShellPage({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends ConsumerState<MainShellPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App 失去焦点/进入后台立即锁定验证器（内存会话失效），不保留密钥访问能力。
    // 走 lockForBackground 而非 lock：系统身份验证弹窗会让窗口短暂失焦，
    // 直接作废会话会让用户「刚验完指纹就被判定为进入后台并重新锁定」。
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      final settings = ref.read(appSettingsServiceProvider);
      if (settings.mfaLockOnBackground) {
        ref.read(mfaLockServiceProvider).lockForBackground();
      }
    }
  }

  IconData _iconOf(AppTabId tab, {required bool selected}) {
    switch (tab) {
      case AppTabId.tasks:
        return selected
            ? Icons.checklist_rtl_rounded
            : Icons.checklist_outlined;
      case AppTabId.workspace:
        return selected ? Icons.grid_view_rounded : Icons.grid_view_outlined;
      case AppTabId.knowledge:
        return selected ? Icons.menu_book_rounded : Icons.menu_book_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final panelOpen = ref.watch(aiPanelOpenProvider);
    return PopScope(
      // 面板展开时返回键只关闭面板。
      // 否则系统返回会把承载整个工作区的 Shell 路由弹掉，导航树与其上的
      // 悬浮层在同一帧被销毁，容易触发渲染对象重复 detach 的框架断言。
      canPop: !panelOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(aiPanelOpenProvider.notifier).close();
      },
      child: Scaffold(
        body: AiFloatingOverlay(child: widget.navigationShell),
        bottomNavigationBar: NavigationBar(
          selectedIndex: AppTabId.fromIndex(
            widget.navigationShell.currentIndex,
          ).tabIndex,
          onDestinationSelected: (index) {
            // 切换 Tab 时收起 AI 面板，避免面板遮挡新页面。
            ref.read(aiPanelOpenProvider.notifier).close();
            widget.navigationShell.goBranch(
              AppTabId.fromIndex(index).tabIndex,
              // 再次点击当前 Tab 时回到该分支的初始页面。
              initialLocation: index == widget.navigationShell.currentIndex,
            );
          },
          destinations: <NavigationDestination>[
            for (final tab in AppTabId.values)
              NavigationDestination(
                icon: Icon(_iconOf(tab, selected: false)),
                selectedIcon: Icon(_iconOf(tab, selected: true)),
                label: tab.labelOf(l10n),
                tooltip: tab.labelOf(l10n),
              ),
          ],
        ),
      ),
    );
  }
}
