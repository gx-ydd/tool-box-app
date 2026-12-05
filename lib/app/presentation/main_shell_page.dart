import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_strings.dart';
import '../../features/ai_assistant/presentation/providers/ai_panel_provider.dart';
import '../providers/app_providers.dart';
import '../shell/ai_floating_overlay.dart';

/// 主框架：底部三个 Tab（工作台 / 待办 / 知识库）。
///
/// 使用 `StatefulShellRoute.indexedStack` 保留各 Tab 的导航栈、滚动位置与筛选状态；
/// 全局 AI 助手以悬浮入口叠加在内容之上，不再占用底部 Tab。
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
    // App 进入后台立即锁定验证器（内存会话失效），不保留任何密钥访问能力。
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      final settings = ref.read(appSettingsServiceProvider);
      if (settings.mfaLockOnBackground) {
        ref.read(mfaLockServiceProvider).lock(message: '应用进入后台，验证器已锁定');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final panelOpen = ref.watch(aiPanelOpenProvider);
    return PopScope(
      // 面板展开时返回键只关闭面板。
      // 否则系统返回会把承载整个工作台的 Shell 路由弹掉，工作台导航树与其上的
      // 悬浮层在同一帧被销毁，容易触发渲染对象重复 detach 的框架断言。
      canPop: !panelOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(aiPanelOpenProvider.notifier).close();
      },
      child: Scaffold(
        body: AiFloatingOverlay(child: widget.navigationShell),
        bottomNavigationBar: NavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: (index) {
            // 切换 Tab 时收起 AI 面板，避免面板遮挡新页面。
            ref.read(aiPanelOpenProvider.notifier).close();
            widget.navigationShell.goBranch(
              index,
              // 再次点击当前 Tab 时回到该分支的初始页面。
              initialLocation: index == widget.navigationShell.currentIndex,
            );
          },
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: AppStrings.tabWorkspace,
            ),
            NavigationDestination(
              icon: Icon(Icons.checklist_outlined),
              selectedIcon: Icon(Icons.checklist_rtl_rounded),
              label: AppStrings.tabTodo,
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: AppStrings.tabKnowledge,
            ),
          ],
        ),
      ),
    );
  }
}
