import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/security/biometric_service.dart';

/// 空闲锁定定时器工厂，仅用于测试注入。
typedef MfaIdleTimerFactory =
    Timer Function(Duration delay, void Function() callback);

/// MFA 解锁会话状态（仅存在于内存，禁止持久化）。
class MfaLockState {
  const MfaLockState({
    this.unlocked = false,
    this.authenticating = false,
    this.unlockedAt,
    this.message,
  });

  final bool unlocked;
  final bool authenticating;
  final DateTime? unlockedAt;

  /// 最近一次失败原因，仅用于界面提示。
  final String? message;

  MfaLockState copyWith({
    bool? unlocked,
    bool? authenticating,
    DateTime? Function()? unlockedAt,
    String? Function()? message,
  }) {
    return MfaLockState(
      unlocked: unlocked ?? this.unlocked,
      authenticating: authenticating ?? this.authenticating,
      unlockedAt: unlockedAt != null ? unlockedAt() : this.unlockedAt,
      message: message != null ? message() : this.message,
    );
  }
}

/// MFA 锁定与解锁会话服务。
///
/// 安全约定（V3.3.1 加固）：
/// - 解锁状态只保存在内存，App 进入后台/重启立即失效；
///   生命周期事件走 [lockForBackground]，本机验证弹窗引起的短暂失焦不会中断验证；
/// - 「是否已解锁」由本服务统一判定，UI 状态不能作为密钥访问依据；
/// - 空闲超时由**主动定时器**触发锁定，不依赖用户再次进入页面；
/// - 每次锁定都会递增 [sessionGeneration]，使所有进行中的异步验证、
///   密钥读取结果作废，避免「验证期间被锁定后旧结果又建立会话」；
/// - 验证码的自动刷新**不会**续期，只有真实用户操作才调用 [touch]。
class MfaLockService {
  MfaLockService({
    required LocalAuthenticator authenticator,
    int idleSeconds = AppConstants.mfaDefaultIdleLockSeconds,
    DateTime Function()? clock,
    MfaIdleTimerFactory? idleTimerFactory,
  }) : _authenticator = authenticator,
       _idleSeconds = idleSeconds,
       _clock = clock ?? DateTime.now,
       _timerFactory = idleTimerFactory ?? _defaultTimerFactory;

  /// 允许复用「刚刚验证过」的会话直接执行敏感操作的时间窗口。
  static const Duration freshAuthWindow = Duration(seconds: 60);

  static Timer _defaultTimerFactory(Duration delay, void Function() callback) =>
      Timer(delay, callback);

  final LocalAuthenticator _authenticator;
  final DateTime Function() _clock;
  final MfaIdleTimerFactory _timerFactory;

  int _idleSeconds;
  Timer? _idleTimer;
  bool _disposed = false;

  /// 本次验证进行中是否收到过「App 失焦/进入后台」事件。
  ///
  /// 系统生物识别弹窗是独立窗口，弹出时宿主 Activity 会短暂失去焦点，
  /// Flutter 因此回调 `inactive`（部分 ROM 还会短暂 `paused`）。
  /// 这个失焦并非用户真的把 App 切走，若按后台锁定处理，
  /// 用户刚验完指纹就会被判定「应用进入后台，验证器已锁定」，
  /// 且成功结果会因会话代际变化被丢弃。
  /// 因此验证进行中只做记录、不递增代际，验证结束再按结果处理：
  /// 成功说明用户就在设备旁（建立会话），失败/取消本就保持锁定。
  bool _backgroundedDuringAuth = false;

  /// 会话代际：每次开始验证或锁定都会变化。
  ///
  /// 异步流程在 `await` 前记录代际，`await` 后比对；
  /// 不一致说明期间发生过锁定或新的验证，旧结果必须丢弃。
  int _sessionGeneration = 0;

  final ValueNotifier<MfaLockState> state = ValueNotifier<MfaLockState>(
    const MfaLockState(),
  );

  int get idleSeconds => _idleSeconds;

  /// 当前会话代际，供页面判断异步结果是否仍然有效。
  int get sessionGeneration => _sessionGeneration;

  /// 是否有待执行的空闲锁定定时器（测试用）。
  @visibleForTesting
  bool get hasIdleTimer => _idleTimer != null;

  void updateIdleSeconds(int seconds) {
    _idleSeconds = seconds.clamp(0, 3600);
    // 缩短空闲时间后立即按新规则重新评估，必要时直接锁定。
    _syncIdleTimer();
  }

  /// 当前是否存在有效的解锁会话（纯查询，不改变状态）。
  bool get isUnlocked {
    if (!state.value.unlocked) return false;
    final unlockedAt = state.value.unlockedAt;
    if (unlockedAt == null) return false;
    if (_idleSeconds <= 0) return true;
    return _clock().difference(unlockedAt).inSeconds < _idleSeconds;
  }

  /// 当前会话是否在 [freshAuthWindow] 内完成过身份验证。
  ///
  /// 导出加密备份等高风险操作必须满足该条件，
  /// 不能只依赖一个「尚未过期」的普通解锁会话。
  bool get hasFreshAuthentication {
    if (!isUnlocked) return false;
    final unlockedAt = state.value.unlockedAt;
    if (unlockedAt == null) return false;
    return _clock().difference(unlockedAt) <= freshAuthWindow;
  }

  /// 校验解锁会话；失效时顺手置为锁定。
  bool ensureUnlocked({String? expiredMessage}) {
    if (isUnlocked) return true;
    if (state.value.unlocked) {
      lock(message: expiredMessage ?? '验证器已锁定，请重新验证身份');
    }
    return false;
  }

  /// 记录一次真实的用户操作，重新开始空闲计时。
  ///
  /// 只允许在已解锁且会话仍有效时调用。
  /// 验证码的自动刷新（每秒重算）**不得**调用本方法，
  /// 否则解锁会话会被无限延长。
  void touch() {
    if (!state.value.unlocked) return;
    if (!isUnlocked) {
      lock(message: '长时间未操作，验证器已自动锁定');
      return;
    }
    _setState(state.value.copyWith(unlockedAt: () => _clock()));
  }

  /// 主动锁定：页面退出、用户点击锁定、空闲超时、会话失效。
  void lock({String? message}) {
    // 无论当前是否已解锁都递增代际，确保进行中的异步验证作废。
    _sessionGeneration++;
    _backgroundedDuringAuth = false;
    _cancelIdleTimer();
    state.value = MfaLockState(message: message);
  }

  /// 由 App 生命周期（失焦/进入后台）触发的锁定。
  ///
  /// 与 [lock] 的唯一区别：**本机身份验证进行中不中断验证**。
  /// 系统生物识别弹窗会让宿主 Activity 失去焦点（Flutter 报 `inactive`），
  /// 直接 [lock] 会让用户刚验完指纹就被判定为进入后台并作废成功结果。
  /// 验证中只记录事件，验证失败/取消时用 [message] 作为锁定原因。
  void lockForBackground({String message = '应用进入后台，验证器已锁定'}) {
    if (_disposed) return;
    if (state.value.authenticating) {
      _backgroundedDuringAuth = true;
      return;
    }
    lock(message: message);
  }

  /// 强制重新验证：先锁定再发起一次新的身份验证。
  ///
  /// 用于导出备份等必须「刚刚验证过」的高风险操作。
  Future<LocalAuthResult> reauthenticate({String reason = '请重新验证身份'}) async {
    lock(message: '需要重新验证身份');
    return unlock(reason: reason);
  }

  /// 发起本地身份验证；成功后建立内存会话。
  Future<LocalAuthResult> unlock({String reason = '验证身份以查看动态验证码'}) async {
    if (isUnlocked) return const LocalAuthResult(LocalAuthOutcome.success);
    if (state.value.authenticating) {
      return const LocalAuthResult(LocalAuthOutcome.cancelled);
    }
    if (_disposed) {
      return const LocalAuthResult(LocalAuthOutcome.cancelled);
    }

    final attempt = ++_sessionGeneration;
    _backgroundedDuringAuth = false;
    _setState(state.value.copyWith(authenticating: true, message: () => null));

    final availability = await _authenticator.availability();
    // 验证期间可能已锁定/进入后台/发起新的验证：旧结果一律丢弃。
    if (!_isAttemptCurrent(attempt)) {
      return const LocalAuthResult(
        LocalAuthOutcome.cancelled,
        message: '验证已取消',
      );
    }
    if (availability == LocalAuthAvailability.unsupported) {
      _setState(
        state.value.copyWith(
          authenticating: false,
          message: () => '当前设备不支持本地身份验证，无法打开验证器',
        ),
      );
      return const LocalAuthResult(
        LocalAuthOutcome.unavailable,
        message: '当前设备不支持本地身份验证',
      );
    }
    if (availability == LocalAuthAvailability.notEnrolled) {
      _setState(
        state.value.copyWith(
          authenticating: false,
          message: () => '请先在系统设置中录入指纹或 Face ID',
        ),
      );
      return const LocalAuthResult(
        LocalAuthOutcome.unavailable,
        message: '设备尚未录入生物识别信息',
      );
    }

    final result = await _authenticator.authenticate(reason: reason);
    if (!_isAttemptCurrent(attempt)) {
      // 关键修复：验证期间被锁定或切到后台，不得用旧结果重新建立会话。
      _backgroundedDuringAuth = false;
      return const LocalAuthResult(
        LocalAuthOutcome.cancelled,
        message: '验证期间已锁定，请重新验证',
      );
    }
    // 验证期间由系统弹窗引起的失焦不算「真的进入后台」：
    // 成功即建立会话（用户刚刚在本机完成认证），失败/取消才按其原因提示。
    final interruptedByBackground = _backgroundedDuringAuth;
    _backgroundedDuringAuth = false;
    if (result.isSuccess) {
      _setState(MfaLockState(unlocked: true, unlockedAt: _clock()));
    } else {
      _setState(
        MfaLockState(
          unlocked: false,
          message: interruptedByBackground && result.message == null
              ? '应用进入后台，验证器已锁定，请重新验证'
              : result.message ?? '身份验证未通过',
        ),
      );
    }
    return result;
  }

  /// 释放定时器与监听；Provider 销毁或页面退出时调用。
  ///
  /// 幂等：重复调用不会再次 dispose ValueNotifier。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancelIdleTimer();
    state.dispose();
  }

  // ------------------------------------------------------------ 内部方法

  bool _isAttemptCurrent(int attempt) =>
      !_disposed && attempt == _sessionGeneration;

  void _setState(MfaLockState next) {
    if (_disposed) return;
    state.value = next;
    _syncIdleTimer();
  }

  void _syncIdleTimer() {
    _cancelIdleTimer();
    if (_disposed) return;
    if (!state.value.unlocked || _idleSeconds <= 0) return;
    final unlockedAt = state.value.unlockedAt;
    if (unlockedAt == null) return;

    final elapsed = _clock().difference(unlockedAt);
    final remaining = Duration(seconds: _idleSeconds) - elapsed;
    if (remaining <= Duration.zero) {
      _lockForIdle();
      return;
    }
    _idleTimer = _timerFactory(remaining, _onIdleTimer);
  }

  void _onIdleTimer() {
    _idleTimer = null;
    if (_disposed || !state.value.unlocked) return;
    if (!isUnlocked) {
      _lockForIdle();
      return;
    }
    // 时钟被调整导致剩余时间重新变正时，继续排程而不是直接放弃保护。
    _syncIdleTimer();
  }

  void _lockForIdle() {
    _sessionGeneration++;
    _backgroundedDuringAuth = false;
    _cancelIdleTimer();
    state.value = const MfaLockState(message: '长时间未操作，验证器已自动锁定');
  }

  void _cancelIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }
}
