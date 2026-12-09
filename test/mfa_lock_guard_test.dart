import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/biometric_service.dart';
import 'package:zodiac/core/services/secure_storage_service.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_lock_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_secret_store.dart';

/// 可手动推进的时钟。
class _FakeClock {
  DateTime _now = DateTime(2026, 12, 6, 12);
  Duration _elapsed = Duration.zero;

  DateTime now() => _now;

  /// 单调时间：`MfaLockService` 用它计算会话时长，必须与系统时间同步推进。
  Duration elapsed() => _elapsed;

  void advance(Duration duration) {
    _now = _now.add(duration);
    _elapsed += duration;
  }
}

/// 可控的本地身份验证：支持挂起，模拟「验证中」。
class _ControllableAuthenticator implements LocalAuthenticator {
  _ControllableAuthenticator();

  bool succeeds = true;
  int calls = 0;

  /// 非空时优先作为返回结果，用于模拟「用户在弹窗里点取消」。
  LocalAuthOutcome? outcome;

  /// 非空时，`authenticate` 会等待该 Completer，用于模拟验证进行中。
  Completer<void>? pending;

  @override
  Future<LocalAuthAvailability> availability() async =>
      LocalAuthAvailability.available;

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async {
    calls++;
    final gate = pending;
    if (gate != null) await gate.future;
    final resolved =
        outcome ??
        (succeeds ? LocalAuthOutcome.success : LocalAuthOutcome.failed);
    return LocalAuthResult(
      resolved,
      message: resolved == LocalAuthOutcome.failed ? '身份验证未通过' : null,
    );
  }
}

/// 可挂起读取的安全存储。
class _DelayedSecureStorage extends SecureStorageService {
  final Map<String, String> data = <String, String>{};

  /// 非空时，`read` 会等待该 Completer。
  Completer<void>? pendingRead;

  @override
  Future<String?> read(String key) async {
    final gate = pendingRead;
    if (gate != null) await gate.future;
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);
}

void main() {
  late _FakeClock clock;
  late _ControllableAuthenticator authenticator;
  late _DelayedSecureStorage storage;
  late MfaLockService lockService;
  late List<({Duration delay, void Function() fire})> timers;

  setUp(() {
    LoggerUtils.configure(enableVerbose: false);
    clock = _FakeClock();
    authenticator = _ControllableAuthenticator();
    storage = _DelayedSecureStorage();
    timers = <({Duration delay, void Function() fire})>[];
    lockService = MfaLockService(
      authenticator: authenticator,
      idleSeconds: 60,
      clock: clock.now,
      monotonicClock: clock.elapsed,
      idleTimerFactory: (delay, callback) {
        timers.add((delay: delay, fire: callback));
        return Timer(const Duration(days: 30), () {});
      },
    );
  });

  tearDown(() {
    lockService.dispose();
  });

  Future<void> unlock() async {
    final result = await lockService.unlock();
    expect(result.isSuccess, isTrue);
    expect(lockService.isUnlocked, isTrue);
  }

  /// 触发最近一个空闲定时器。
  void fireLastTimer() {
    expect(timers, isNotEmpty, reason: '解锁后应排程空闲锁定定时器');
    timers.last.fire();
  }

  MfaSecretStore buildStore() =>
      MfaSecretStore(secureStorage: storage, lockService: lockService);

  group('空闲自动锁定', () {
    test('解锁后按空闲时长排程主动锁定，超时后自动失效', () async {
      await unlock();
      expect(lockService.hasIdleTimer, isTrue);
      expect(timers.last.delay, const Duration(seconds: 60));

      clock.advance(const Duration(seconds: 61));
      fireLastTimer();

      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.unlocked, isFalse);
      expect(lockService.hasIdleTimer, isFalse);
      expect(lockService.state.value.message, contains('自动锁定'));
    });

    test('验证码自动刷新（反复读取密钥）不会延长解锁会话', () async {
      storage.data[MfaSecretStore.keyOf('acc')] = 'JBSWY3DPEHPK3PXP';
      await unlock();
      final store = buildStore();

      // 模拟 11 次「每秒刷新」：读取 11 次密钥，共推进 55 秒（仍在会话内）。
      for (var i = 0; i < 11; i++) {
        clock.advance(const Duration(seconds: 5));
        await store.read('acc');
      }
      clock.advance(const Duration(seconds: 6));
      fireLastTimer();

      expect(lockService.isUnlocked, isFalse, reason: '自动刷新不得续期');
      await expectLater(
        store.read('acc'),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
    });

    test('真实用户操作 touch 才会续期', () async {
      await unlock();
      clock.advance(const Duration(seconds: 50));
      lockService.touch();
      clock.advance(const Duration(seconds: 50));

      expect(lockService.isUnlocked, isTrue, reason: 'touch 后重新计时');
      timers.last.fire();
      expect(lockService.isUnlocked, isTrue);

      clock.advance(const Duration(seconds: 11));
      timers.last.fire();
      expect(lockService.isUnlocked, isFalse);
    });

    test('不依赖再次访问页面：定时器触发即锁定', () async {
      await unlock();
      clock.advance(const Duration(seconds: 61));
      // 不调用 ensureUnlocked / isUnlocked，直接触发定时器。
      fireLastTimer();
      expect(lockService.state.value.unlocked, isFalse);
    });
  });

  group('锁定时机与清理', () {
    test('手动锁定后立即取消定时器', () async {
      await unlock();
      expect(lockService.hasIdleTimer, isTrue);
      lockService.lock(message: '手动锁定');
      expect(lockService.hasIdleTimer, isFalse);
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.message, '手动锁定');
    });

    test('后台切换锁定后无法再生成验证码', () async {
      storage.data[MfaSecretStore.keyOf('acc')] = 'JBSWY3DPEHPK3PXP';
      await unlock();
      final store = buildStore();
      expect(await store.read('acc'), 'JBSWY3DPEHPK3PXP');

      lockService.lock(message: '应用进入后台，验证器已锁定');
      await expectLater(store.read('acc'), throwsA(isA<AppException>()));
    });

    test('缩短空闲时长会立即按新规则重新评估', () async {
      await unlock();
      clock.advance(const Duration(seconds: 30));
      lockService.updateIdleSeconds(10);
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.unlocked, isFalse);
    });
  });

  group('异步竞争保护', () {
    test('密钥读取过程中被锁定：旧结果作废', () async {
      storage.data[MfaSecretStore.keyOf('acc')] = 'JBSWY3DPEHPK3PXP';
      await unlock();
      final store = buildStore();

      final gate = Completer<void>();
      storage.pendingRead = gate;
      final future = store.read('acc');

      // 读取尚未返回时锁定。
      lockService.lock(message: '应用进入后台，验证器已锁定');
      storage.pendingRead = null;
      gate.complete();

      await expectLater(
        future,
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
    });

    test('生物识别进行中被锁定：成功结果不得重建会话', () async {
      final gate = Completer<void>();
      authenticator.pending = gate;
      final future = lockService.unlock();

      // 等待进入 authenticating 状态。
      await Future<void>.delayed(Duration.zero);
      expect(lockService.state.value.authenticating, isTrue);

      lockService.lock(message: '应用进入后台，验证器已锁定');
      authenticator.pending = null;
      gate.complete();

      final result = await future;
      expect(result.isSuccess, isFalse);
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.unlocked, isFalse);
    });

    test('生物识别进行中重新发起锁定后，新会话需重新验证', () async {
      final gate = Completer<void>();
      authenticator.pending = gate;
      final first = lockService.unlock();
      await Future<void>.delayed(Duration.zero);

      lockService.lock(message: '会话已失效');
      authenticator.pending = null;
      gate.complete();
      final firstResult = await first;
      expect(firstResult.isSuccess, isFalse);

      final second = await lockService.unlock();
      expect(second.isSuccess, isTrue);
      expect(lockService.isUnlocked, isTrue);
      expect(authenticator.calls, 2);
    });

    test('页面销毁（dispose）后旧异步结果不会改变状态', () async {
      final gate = Completer<void>();
      authenticator.pending = gate;
      final future = lockService.unlock();
      await Future<void>.delayed(Duration.zero);

      final stateRef = lockService.state;
      lockService.dispose();
      authenticator.pending = null;
      gate.complete();

      final result = await future;
      expect(result.isSuccess, isFalse);
      // 已 dispose 的 ValueNotifier 不得再被写入（写入会抛错）。
      expect(stateRef.value.unlocked, isFalse);
    });
  });

  group('会话新鲜度', () {
    test('刚解锁的会话视为新鲜，超过窗口后不再新鲜', () async {
      await unlock();
      expect(lockService.hasFreshAuthentication, isTrue);
      clock.advance(
        MfaLockService.freshAuthWindow + const Duration(seconds: 1),
      );
      expect(lockService.hasFreshAuthentication, isFalse);
    });

    test('重新验证会先锁定再建立新会话', () async {
      await unlock();
      clock.advance(const Duration(seconds: 30));
      final generationBefore = lockService.sessionGeneration;

      final result = await lockService.reauthenticate();
      expect(result.isSuccess, isTrue);
      expect(lockService.sessionGeneration, greaterThan(generationBefore));
      expect(lockService.hasFreshAuthentication, isTrue);
    });
  });

  group('系统验证弹窗引起的失焦（后台锁定回归）', () {
    test('验证进行中收到后台事件不中断验证，成功后正常解锁', () async {
      final gate = Completer<void>();
      authenticator.pending = gate;
      final future = lockService.unlock();
      await Future<void>.delayed(Duration.zero);
      expect(lockService.state.value.authenticating, isTrue);

      // 生物识别弹窗弹出 → 宿主窗口失焦 → Flutter 回调 inactive
      // → MainShellPage 走 lockForBackground。
      lockService.lockForBackground();
      expect(
        lockService.state.value.authenticating,
        isTrue,
        reason: '系统弹窗引起的失焦不得中断进行中的验证',
      );
      expect(lockService.state.value.message, isNull);

      authenticator.pending = null;
      gate.complete();
      final result = await future;

      expect(result.isSuccess, isTrue);
      expect(lockService.isUnlocked, isTrue);
      expect(lockService.state.value.message, isNull);
      expect(lockService.hasIdleTimer, isTrue, reason: '解锁后必须重新排程空闲锁定');
    });

    test('验证中失焦后用户取消：提示进入后台导致锁定', () async {
      authenticator.outcome = LocalAuthOutcome.cancelled;
      final gate = Completer<void>();
      authenticator.pending = gate;
      final future = lockService.unlock();
      await Future<void>.delayed(Duration.zero);

      lockService.lockForBackground();
      authenticator.pending = null;
      gate.complete();
      final result = await future;

      expect(result.isSuccess, isFalse);
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.message, contains('进入后台'));
    });

    test('未在验证时的后台事件立即锁定', () async {
      await unlock();

      lockService.lockForBackground();
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.hasIdleTimer, isFalse);
      expect(lockService.state.value.message, '应用进入后台，验证器已锁定');
    });

    test('真正的 lock() 仍会作废进行中的验证', () async {
      final gate = Completer<void>();
      authenticator.pending = gate;
      final future = lockService.unlock();
      await Future<void>.delayed(Duration.zero);

      // 页面退出、手动锁定、空闲超时都必须走 lock()，语义不能退化成延后处理。
      lockService.lock(message: '页面已退出');
      authenticator.pending = null;
      gate.complete();
      final result = await future;

      expect(result.isSuccess, isFalse);
      expect(lockService.isUnlocked, isFalse);
      expect(lockService.state.value.message, '页面已退出');
    });

    test('主框架的生命周期锁定必须走 lockForBackground', () {
      // 若回退成 lock()，用户验完指纹又会被判「进入后台已锁定」。
      final source = File(
        'lib/app/presentation/main_shell_page.dart',
      ).readAsStringSync();
      expect(source.contains('lockForBackground'), isTrue);
      expect(
        source.contains('mfaLockServiceProvider).lock('),
        isFalse,
        reason: '生命周期回调不得直接 lock',
      );
    });
  });
}
