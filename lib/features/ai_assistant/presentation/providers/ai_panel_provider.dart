import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 全局 AI 面板的开合状态。
///
/// 单独抽成 Provider 的原因：
/// - 悬浮入口在 `MainShellPage` 的 body 内渲染，而返回键拦截在 `Scaffold` 外层，
///   两者需要共享同一份状态；
/// - 面板开合会影响返回键语义，必须只有一个事实来源，避免出现
///   「面板已关但返回键仍被拦截」这类状态分裂。
class AiPanelNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;

  void close() => state = false;

  void toggle() => state = !state;
}

/// 面板是否展开。
final NotifierProvider<AiPanelNotifier, bool> aiPanelOpenProvider =
    NotifierProvider<AiPanelNotifier, bool>(AiPanelNotifier.new);
