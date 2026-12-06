import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/logger_utils.dart';

/// 敏感页面的系统级防护（Android FLAG_SECURE）。
///
/// 能力边界（必须如实说明）：
/// - Android：通过 `FLAG_SECURE` 阻止系统截图与「最近任务」缩略图预览；
/// - iOS：系统不提供禁止截图的公开 API，只能做后台模糊遮挡，
///   **不能**声称已禁止截图（用户仍可用系统快捷键截图）；
/// - 桌面/测试环境：通道不存在时静默降级，不阻塞页面。
///
/// 使用引用计数：多个敏感页面嵌套时（列表 → 详情 → 编辑），
/// 只有全部离开后才解除保护，避免子页面 pop 时提前暴露父页面。
class ScreenProtectionService {
  ScreenProtectionService._();

  static final ScreenProtectionService instance = ScreenProtectionService._();

  static const MethodChannel _channel = MethodChannel('app.zodiac/screen');

  int _depth = 0;
  bool? _applied;
  bool _unsupported = false;

  /// 当前嵌套的敏感页面数量（测试用）。
  @visibleForTesting
  int get activeDepth => _depth;

  /// 原生侧当前是否已开启保护（测试用）。
  @visibleForTesting
  bool get isProtectionActive => _applied ?? false;

  /// 原生是否不支持该能力（iOS / 桌面 / 测试）。
  @visibleForTesting
  bool get isUnsupported => _unsupported;

  /// 进入一个敏感页面。
  Future<void> enter() async {
    _depth++;
    await _apply();
  }

  /// 离开一个敏感页面。
  Future<void> leave() async {
    if (_depth > 0) _depth--;
    await _apply();
  }

  /// 重新向原生确认状态（App 回到前台、路由重建后调用）。
  Future<void> refresh() => _apply(force: true);

  Future<void> _apply({bool force = false}) async {
    final desired = _depth > 0;
    if (_unsupported) return;
    // 从未开启过保护且当前也不需要保护：不发无意义的关闭指令。
    if (!force && _depth == 0 && _applied != true) return;
    if (!force && _applied == desired) return;
    try {
      final result = await _channel.invokeMethod<String>('setSecure', {
        'secure': desired,
      });
      if (result == 'unsupported') {
        _unsupported = true;
        LoggerUtils.i('当前平台不支持系统级截图保护，已降级为页面级遮挡');
        return;
      }
      _applied = desired;
      LoggerUtils.i('敏感页面保护已${desired ? '开启' : '关闭'}');
    } on MissingPluginException {
      _unsupported = true;
      LoggerUtils.i('截图保护通道不可用（测试或桌面环境），已忽略');
    } on PlatformException catch (error) {
      // 原生失败不能阻塞用户操作，但要留下诊断信息。
      LoggerUtils.w('设置截图保护失败：${error.code}');
    }
  }

  /// 仅测试使用：重置内部状态。
  @visibleForTesting
  void resetForTest() {
    _depth = 0;
    _applied = null;
    _unsupported = false;
  }
}
