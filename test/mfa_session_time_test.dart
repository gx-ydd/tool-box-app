import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/security/biometric_service.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_lock_service.dart';

/// 可分别推进「系统时间」与「单调时间」的时钟。
///
/// 系统时间可以被用户改（甚至往前调），单调时间只能前进——
/// 这正是 [MfaLockService] 用单调时钟计算会话时长的原因。
class _SplitClock {
  DateTime wall = DateTime(2026, 12, 9, 10);
  Duration monotonic = Duration.zero;

  DateTime wallNow() => wall;
  Duration monotonicNow() => monotonic;

  /// 时间正常流逝：两者同步前进。
  void advance(Duration duration) {
    wall = wall.add(duration);
    monotonic += duration;
  }

  /// 用户把系统时间往前拨（单调时间不变）。
  void rewindWall(Duration duration) {
    wall = wall.subtract(duration);
  }

  /// 用户把系统时间往后拨（单调时间不变）。
  void forwardWall(Duration duration) {
    wall = wall.add(duration);
  }
}

class _AlwaysOkAuthenticator implements LocalAuthenticator {
  @override
  Future<LocalAuthAvailability> availability() async =>
      LocalAuthAvailability.available;

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async =>
      const LocalAuthResult(LocalAuthOutcome.success);
}

void main() {
  late _SplitClock clock;
  late MfaLockService lockService;
  late List<({Duration delay, void Function() fire})> timers;

  setUp(() {
    LoggerUtils.configure(enableVerbose: false);
    clock = _SplitClock();
    timers = <({Duration delay, void Function() fire})>[];
    lockService = MfaLockService(
      authenticator: _AlwaysOkAuthenticator(),
      idleSeconds: 60,
      clock: clock.wallNow,
      monotonicClock: clock.monotonicNow,
      idleTimerFactory: (delay, callback) {
        timers.add((delay: delay, fire: callback));
        return Timer(const Duration(days: 30), () {});
      },
    );
  });

  tearDown(() => lockService.dispose());

  void fireLastTimer() {
    expect(timers, isNotEmpty, reason: '解锁后应排程空闲锁定定时器');
    timers.last.fire();
  }

  group('R03 认证时间与活动时间分离', () {
    test('用户持续操作不会刷新真实认证时间', () async {
      await lockService.unlock();
      expect(lockService.hasFreshAuthentication, isTrue);

      // 每 20 秒操作一次，共 3 分钟：会话一直有效，但认证时间不变。
      for (var i = 0; i < 9; i++) {
        clock.advance(const Duration(seconds: 20));
        lockService.touch();
        expect(lockService.isUnlocked, isTrue);
      }

      expect(
        lockService.activityElapsed,
        lessThan(const Duration(seconds: 60)),
        reason: 'touch 应重置活动计时',
      );
      expect(
        lockService.authenticatedElapsed,
        greaterThan(MfaLockService.freshAuthWindow),
        reason: '持续操作不得让「刚刚验证过」永久成立',
      );
      expect(lockService.hasFreshAuthentication, isFalse);
    });

    test('普通空闲续期仍然正常（touch 后重新计时）', () async {
      await lockService.unlock();
      clock.advance(const Duration(seconds: 50));
      lockService.touch();
      clock.advance(const Duration(seconds: 50));

      expect(lockService.isUnlocked, isTrue);
      fireLastTimer();
      expect(lockService.isUnlocked, isTrue, reason: '续期后不应被锁定');

      clock.advance(const Duration(seconds: 11));
      fireLastTimer();
      expect(lockService.isUnlocked, isFalse);
    });

    test('系统时间往前拨不会延长会话', () async {
      await lockService.unlock();
      clock.advance(const Duration(seconds: 30));
      // 用户把系统时间往回拨 10 小时，单调时间照常前进到 61 秒。
      clock.rewindWall(const Duration(hours: 10));
      clock.advance(const Duration(seconds: 31));

      expect(
        lockService.isUnlocked,
        isFalse,
        reason: '会话时长必须按单调时钟判断，不能被系统时间回拨绕过',
      );
      // 空闲定时器到点后必须真正清掉会话状态（不只是查询结果为 false）。
      fireLastTimer();
      expect(lockService.state.value.unlocked, isFalse);
    });

    test('系统时间往后拨不会误延长「新鲜认证」', () async {
      await lockService.unlock();
      clock.forwardWall(const Duration(days: 1));

      // 单调时间没变：会话仍然有效且新鲜（用户没有离开设备），
      // 但这是「时间被改」而不是真实经过一天，后续仍按单调时间老化。
      expect(lockService.isUnlocked, isTrue);
      clock.advance(
        MfaLockService.freshAuthWindow + const Duration(seconds: 1),
      );
      expect(lockService.hasFreshAuthentication, isFalse);
    });

    test('锁定后进行中的异步验证结果无效（代际校验仍生效）', () async {
      final gate = Completer<void>();
      final service = MfaLockService(
        authenticator: _GatedAuthenticator(gate),
        idleSeconds: 60,
        clock: clock.wallNow,
        monotonicClock: clock.monotonicNow,
      );
      addTearDown(service.dispose);

      final future = service.unlock();
      await Future<void>.delayed(Duration.zero);
      expect(service.state.value.authenticating, isTrue);

      service.lock(message: '页面已退出');
      gate.complete();

      final result = await future;
      expect(result.isSuccess, isFalse);
      expect(service.isUnlocked, isFalse);
    });
  });
}

class _GatedAuthenticator implements LocalAuthenticator {
  _GatedAuthenticator(this.gate);

  final Completer<void> gate;

  @override
  Future<LocalAuthAvailability> availability() async =>
      LocalAuthAvailability.available;

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async {
    await gate.future;
    return const LocalAuthResult(LocalAuthOutcome.success);
  }
}
