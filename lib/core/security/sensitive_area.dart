import 'package:flutter/material.dart';

import 'screen_protection_service.dart';

/// 敏感页面容器：进入时开启系统级防护，离开时按引用计数解除。
///
/// 为什么不只在 `initState/dispose` 里开关全局状态：
/// - 敏感页面可能嵌套（列表 → 账号详情 → 编辑），子页面 pop 时父页面仍在屏幕上，
///   直接关闭保护会让父页面暴露在最近任务缩略图中；
/// - App 从后台回到前台、路由重建后系统状态可能已被重置，需要重新确认。
///
/// 这里用引用计数 + 生命周期重新确认来覆盖上述两类场景。
class SensitiveArea extends StatefulWidget {
  const SensitiveArea({super.key, required this.child});

  final Widget child;

  @override
  State<SensitiveArea> createState() => _SensitiveAreaState();
}

class _SensitiveAreaState extends State<SensitiveArea>
    with WidgetsBindingObserver {
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enter();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leave();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 回到前台后重新确认保护状态，避免系统清理标志位后静默失效。
      ScreenProtectionService.instance.refresh();
    }
  }

  void _enter() {
    if (_entered) return;
    _entered = true;
    ScreenProtectionService.instance.enter();
  }

  void _leave() {
    if (!_entered) return;
    _entered = false;
    ScreenProtectionService.instance.leave();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
