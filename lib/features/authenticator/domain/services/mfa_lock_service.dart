import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/security/biometric_service.dart';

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
/// 安全约定：
/// - 解锁状态只保存在内存，App 重启/进入后台后立即失效；
/// - 「是否已解锁」由本服务统一判定，UI 状态不能作为密钥访问依据；
/// - 空闲超时会自动锁定。
class MfaLockService {
  MfaLockService({
    required LocalAuthenticator authenticator,
    int idleSeconds = AppConstants.mfaDefaultIdleLockSeconds,
    DateTime Function()? clock,
  }) : _authenticator = authenticator,
       _idleSeconds = idleSeconds,
       _clock = clock ?? DateTime.now;

  final LocalAuthenticator _authenticator;
  final DateTime Function() _clock;

  int _idleSeconds;

  final ValueNotifier<MfaLockState> state = ValueNotifier<MfaLockState>(
    const MfaLockState(),
  );

  int get idleSeconds => _idleSeconds;

  void updateIdleSeconds(int seconds) {
    _idleSeconds = seconds.clamp(0, 3600);
  }

  /// 当前是否存在有效的解锁会话。
  bool get isUnlocked {
    if (!state.value.unlocked) return false;
    final unlockedAt = state.value.unlockedAt;
    if (unlockedAt == null) return false;
    if (_idleSeconds <= 0) return true;
    return _clock().difference(unlockedAt).inSeconds < _idleSeconds;
  }

  /// 校验解锁会话；失效时顺手置为锁定。
  bool ensureUnlocked() {
    if (isUnlocked) return true;
    if (state.value.unlocked) lock();
    return false;
  }

  /// 续期：每次成功读取验证码后刷新空闲计时。
  void touch() {
    if (!state.value.unlocked) return;
    state.value = state.value.copyWith(unlockedAt: () => _clock());
  }

  /// 主动锁定（App 进入后台、用户点击锁定、空闲超时）。
  void lock({String? message}) {
    state.value = MfaLockState(
      unlocked: false,
      authenticating: false,
      message: message,
    );
  }

  /// 发起本地身份验证；成功后建立内存会话。
  Future<LocalAuthResult> unlock({String reason = '验证身份以查看动态验证码'}) async {
    if (isUnlocked) return const LocalAuthResult(LocalAuthOutcome.success);
    if (state.value.authenticating) {
      return const LocalAuthResult(LocalAuthOutcome.cancelled);
    }
    state.value = state.value.copyWith(
      authenticating: true,
      message: () => null,
    );

    final availability = await _authenticator.availability();
    if (availability == LocalAuthAvailability.unsupported) {
      state.value = state.value.copyWith(
        authenticating: false,
        message: () => '当前设备不支持本地身份验证，无法打开验证器',
      );
      return const LocalAuthResult(
        LocalAuthOutcome.unavailable,
        message: '当前设备不支持本地身份验证',
      );
    }
    if (availability == LocalAuthAvailability.notEnrolled) {
      state.value = state.value.copyWith(
        authenticating: false,
        message: () => '请先在系统设置中录入指纹或 Face ID',
      );
      return const LocalAuthResult(
        LocalAuthOutcome.unavailable,
        message: '设备尚未录入生物识别信息',
      );
    }

    final result = await _authenticator.authenticate(reason: reason);
    if (result.isSuccess) {
      state.value = MfaLockState(unlocked: true, unlockedAt: _clock());
    } else {
      state.value = MfaLockState(
        unlocked: false,
        message: result.message ?? '身份验证未通过',
      );
    }
    return result;
  }
}
