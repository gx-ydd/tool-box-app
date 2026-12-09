import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/localization/app_error_messages.dart';
import 'package:zodiac/core/security/biometric_service.dart';
import 'package:zodiac/core/services/secure_storage_service.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/authenticator/data/dao/asset_mfa_relation_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_account_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_category_dao.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_account.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_category.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_account_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_category_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_lock_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_secret_store.dart';
import 'package:zodiac/features/authenticator/domain/services/totp_service.dart';

/// 可按 Key 注入故障的安全存储。
class _FaultyStorage extends SecureStorageService {
  final Map<String, String> data = <String, String>{};
  final List<String> writeLog = <String>[];
  final List<String> deleteLog = <String>[];

  bool failAllWrites = false;

  /// Key 包含任一子串时写入失败。
  final Set<String> failWritePatterns = <String>{};

  /// Key 包含任一子串时删除失败。
  final Set<String> failDeletePatterns = <String>{};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failAllWrites || failWritePatterns.any(key.contains)) {
      throw const AppException(AppErrorType.unknown, '模拟安全存储写入失败');
    }
    writeLog.add(key);
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDeletePatterns.any(key.contains)) {
      throw const AppException(AppErrorType.unknown, '模拟安全存储删除失败');
    }
    deleteLog.add(key);
    data.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);
}

/// 可在指定写入点暂停的安全存储，用于构造**真实**并发竞争。
///
/// 只预先写入 pendingRef 再调用一次 replaceSecret 不构成并发验证：
/// 必须让第一个替换停在阶段中途，第二个请求才有机会与它重叠。
class _GatedStorage extends _FaultyStorage {
  Completer<void>? gate;
  String? gatePattern;
  final Completer<void> entered = Completer<void>();

  void openGate(String pattern) {
    gatePattern = pattern;
    gate = Completer<void>();
  }

  void release() {
    final pendingGate = gate;
    gate = null;
    if (pendingGate != null && !pendingGate.isCompleted) {
      pendingGate.complete();
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final currentGate = gate;
    if (currentGate != null &&
        gatePattern != null &&
        key.contains(gatePattern!)) {
      if (!entered.isCompleted) entered.complete();
      await currentGate.future;
    }
    return super.write(key, value);
  }
}

/// 可注入 SQLite 更新故障的 DAO。
class _FailingUpdateDao extends MfaAccountDao {
  _FailingUpdateDao(super.db);

  bool failUpdate = false;

  @override
  Future<void> update(MfaAccount account) async {
    if (failUpdate) {
      throw const AppException(AppErrorType.database, '模拟 SQLite 元数据更新失败');
    }
    return super.update(account);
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

class _Harness {
  _Harness({
    required this.directory,
    required this.database,
    required this.storage,
    required this.lockService,
    required this.secretStore,
    required this.accountService,
    required this.accountDao,
    required this.totpService,
  });

  final Directory directory;
  final AppDatabase database;
  final _GatedStorage storage;
  final MfaLockService lockService;
  final MfaSecretStore secretStore;
  final MfaAccountService accountService;
  final _FailingUpdateDao accountDao;
  final TotpService totpService;

  Future<void> dispose() async {
    await database.close();
    lockService.dispose();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

Future<_Harness> _createHarness() async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();
  final directory = await Directory.systemTemp.createTemp('zodiac_mfa_replace');
  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: p.join(directory.path, 'mfa.db'),
  );
  final categoryDao = MfaCategoryDao(database.db);
  final accountDao = _FailingUpdateDao(database.db);
  final relationDao = AssetMfaRelationDao(database.db);
  final categoryService = MfaCategoryService(dao: categoryDao);
  final storage = _GatedStorage();
  final lockService = MfaLockService(
    authenticator: _AlwaysOkAuthenticator(),
    idleSeconds: 0,
  );
  final secretStore = MfaSecretStore(
    secureStorage: storage,
    lockService: lockService,
  );
  final totpService = TotpService();
  final accountService = MfaAccountService(
    accountDao: accountDao,
    relationDao: relationDao,
    categoryService: categoryService,
    secretStore: secretStore,
    lockService: lockService,
    totpService: totpService,
  );
  return _Harness(
    directory: directory,
    database: database,
    storage: storage,
    lockService: lockService,
    secretStore: secretStore,
    accountService: accountService,
    accountDao: accountDao,
    totpService: totpService,
  );
}

void main() {
  const oldSecret = 'JBSWY3DPEHPK3PXP';
  const newSecret = 'GEZDGNBVGY3TQOJQ';

  late _Harness harness;

  setUp(() async {
    harness = await _createHarness();
  });

  tearDown(() async {
    await harness.dispose();
  });

  Future<MfaAccount> createAccount({String? secret}) async {
    final account = await harness.accountService.create(
      MfaAccountDraft(
        secret: secret ?? oldSecret,
        issuer: 'GitHub',
        accountName: 'ops@example.com',
      ),
    );
    await harness.lockService.unlock();
    return account;
  }

  String codeOf(MfaAccount account, {String? secret}) {
    return harness.totpService
        .generateWindow(
          secret: secret ?? oldSecret,
          algorithm: account.algorithm,
          digits: account.digits,
          periodSeconds: account.periodSeconds,
        )
        .code;
  }

  group('MFA 密钥替换一致性', () {
    test('已有历史格式密钥可直接读取与生成验证码', () async {
      final account = await createAccount();
      expect(account.secretRef, MfaSecretStore.keyOf(account.id));
      expect(account.secretRef, 'mfa.secret.v1.${account.id}');
      expect(harness.storage.data[account.secretRef], oldSecret);
      expect(
        harness.storage.data.containsKey('mfa.secret.v1.${account.id}'),
        isTrue,
      );

      final window = await harness.accountService.generateWindow(account);
      expect(window.code, codeOf(account));
    });

    test('替换密钥：新密钥+新参数一并生效，旧密钥被清理', () async {
      final account = await createAccount();
      final legacyRef = account.secretRef;

      final updated = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha256,
        digits: 8,
        periodSeconds: 60,
      );

      expect(updated.secretRef, isNot(legacyRef));
      expect(updated.secretRef, contains('.r'));
      expect(updated.algorithm, MfaAlgorithm.sha256);
      expect(updated.digits, 8);
      expect(updated.periodSeconds, 60);
      // 旧密钥已清理，新引用存在。
      expect(harness.storage.data.containsKey(legacyRef), isFalse);
      expect(harness.storage.data[updated.secretRef], newSecret);
      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );

      // 数据库中的参数与密钥引用一致，验证码使用新参数计算。
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.algorithm, MfaAlgorithm.sha256);
      expect(reloaded.secretRef, updated.secretRef);
      final window = await harness.accountService.generateWindow(reloaded);
      final expected = harness.totpService
          .generateWindow(
            secret: newSecret,
            algorithm: MfaAlgorithm.sha256,
            digits: 8,
            periodSeconds: 60,
          )
          .code;
      expect(window.code, expected);
    });

    test('新密钥写入失败：不改动元数据，旧密钥仍可用', () async {
      final account = await createAccount();
      harness.storage.failAllWrites = true;

      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha256,
          digits: 8,
          periodSeconds: 60,
        ),
        throwsA(isA<AppException>()),
      );

      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
      expect(reloaded.algorithm, account.algorithm);
      final window = await harness.accountService.generateWindow(reloaded);
      expect(window.code, codeOf(account));
    });

    test('轮换引用写入失败：清理临时引用，旧密钥仍可用', () async {
      final account = await createAccount();
      harness.storage.failWritePatterns.add('.r');

      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha256,
          digits: 8,
          periodSeconds: 60,
        ),
        throwsA(isA<AppException>()),
      );

      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
      expect(reloaded.algorithm, MfaAlgorithm.sha1);
      expect(harness.storage.data[account.secretRef], oldSecret);
    });

    test('SQLite 元数据更新失败：回滚新引用，旧密钥与旧参数保持可用', () async {
      final account = await createAccount();
      harness.accountDao.failUpdate = true;

      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha256,
          digits: 8,
          periodSeconds: 60,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('原密钥'),
          ),
        ),
      );

      // 不留下任何新引用，避免「新密钥 + 旧参数」。
      expect(
        harness.storage.writeLog.where((key) => key.contains('.r')),
        isNotEmpty,
      );
      expect(
        harness.storage.data.keys.where((key) => key.contains('.r')),
        isEmpty,
      );
      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );

      harness.accountDao.failUpdate = false;
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
      expect(reloaded.algorithm, MfaAlgorithm.sha1);
      final window = await harness.accountService.generateWindow(reloaded);
      expect(window.code, codeOf(account));
    });

    test('旧密钥清理失败：新密钥仍生效，自检可重试清理', () async {
      final account = await createAccount();
      harness.storage.failDeletePatterns.add('mfa.secret.v1.${account.id}');

      final updated = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      expect(updated.secretRef, isNot(account.secretRef));
      // 旧引用残留（删除失败），但新引用可正常读取。
      expect(harness.storage.data.containsKey(account.secretRef), isTrue);
      final window = await harness.accountService.generateWindow(updated);
      expect(window.code, codeOf(updated, secret: newSecret));

      // 自检重试清理旧引用。
      harness.storage.failDeletePatterns.clear();
      final report = await harness.accountService.repairOnStartup();
      expect(report.failed, isEmpty);
      expect(harness.storage.data.containsKey(account.secretRef), isFalse);
    });

    test('中途异常退出（遗留 pending）：自检清理，旧密钥继续可用', () async {
      final account = await createAccount();
      // 模拟「已写入临时引用、尚未提交元数据」后进程被杀。
      await harness.storage.write(
        MfaSecretStore.pendingKeyOf(account.id),
        newSecret,
      );

      final report = await harness.accountService.repairOnStartup();
      expect(report.failed, isEmpty);
      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
      final window = await harness.accountService.generateWindow(reloaded);
      expect(window.code, codeOf(account));
    });

    test('轮换引用丢失时回退到历史密钥，避免误判缺失', () async {
      final account = await createAccount();
      final legacyRef = account.secretRef;
      // 模拟安全存储只恢复了历史键、丢失了轮换键。
      await harness.storage.write(
        MfaSecretStore.rotatedKeyOf(account.id, DateTime(2026, 12, 6)),
        newSecret,
      );
      final rotatedAccount = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      expect(rotatedAccount.secretRef, isNot(legacyRef));

      // 人为删除轮换键、恢复历史键。
      harness.storage.data.remove(rotatedAccount.secretRef);
      harness.storage.data[legacyRef] = oldSecret;

      final report = await harness.accountService.repairOnStartup();
      expect(report.recovered, contains(account.id));
      expect(report.markedMissing, isEmpty);

      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, legacyRef);
      expect(reloaded.storageStatus, MfaStorageStatus.active);
      final window = await harness.accountService.generateWindow(reloaded);
      expect(window.code, codeOf(account));
    });

    test('新密钥与参数不匹配（算法参数非法）时拒绝替换', () async {
      final account = await createAccount();
      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha1,
          digits: 7,
          periodSeconds: 30,
        ),
        throwsA(isA<AppException>()),
      );
      expect(harness.storage.data[account.secretRef], oldSecret);
      expect(
        harness.storage.data.keys.where((key) => key.contains('.r')),
        isEmpty,
      );
    });

    test('未解锁时拒绝替换密钥', () async {
      final account = await createAccount();
      harness.lockService.lock();
      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha1,
          digits: 6,
          periodSeconds: 30,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
      expect(harness.storage.data[account.secretRef], oldSecret);
    });

    test('删除账号会清理轮换引用与历史键', () async {
      final account = await createAccount();
      final legacyRef = account.secretRef;
      final updated = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      // 人为恢复一个历史残留，确认删除会一并清理。
      harness.storage.data[legacyRef] = oldSecret;

      await harness.accountService.delete(updated);
      expect(await harness.accountDao.findById(account.id), isNull);
      expect(harness.storage.data.containsKey(updated.secretRef), isFalse);
      expect(harness.storage.data.containsKey(legacyRef), isFalse);
      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );
      expect(MfaCategory.otherId, isNotEmpty);
    });
  });

  group('R11 密钥引用与算法参数一致性', () {
    test('轮换引用丢失时成套恢复旧密钥与旧参数（算法/位数/周期都不同）', () async {
      final account = await createAccount();
      final legacyRef = account.secretRef;

      // 轮换到完全不同的参数：算法 sha256、8 位、60 秒。
      final rotated = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha256,
        digits: 8,
        periodSeconds: 60,
      );
      expect(rotated.secretRef, isNot(legacyRef));
      expect(rotated.algorithm, MfaAlgorithm.sha256);

      // 安全存储只恢复了历史键、丢了轮换键。
      harness.storage.data.remove(rotated.secretRef);
      harness.storage.data[legacyRef] = oldSecret;

      final report = await harness.accountService.repairOnStartup();

      expect(report.recovered, contains(account.id));
      expect(report.needsRepair, isEmpty);

      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, legacyRef);
      expect(reloaded.storageStatus, MfaStorageStatus.active);
      // 关键：参数必须跟着密钥一起回到旧的一套，
      // 否则「旧密钥 + 新参数」会生成永久错误的验证码。
      expect(reloaded.algorithm, MfaAlgorithm.sha1);
      expect(reloaded.digits, 6);
      expect(reloaded.periodSeconds, 30);
      expect(reloaded.updatedAt, isNotNull);

      final window = await harness.accountService.generateWindow(reloaded);
      expect(window.code, codeOf(account));
    });

    test('无法确认参数匹配时标记待修复，且不删除仍可用的旧密钥', () async {
      final account = await createAccount();
      final legacyRef = account.secretRef;

      // 模拟旧版本遗留：元数据指向一个不存在的轮换引用，
      // 同时没有轮换日志可供判断参数。
      final orphanRef = '${MfaSecretStore.legacyKeyOf(account.id)}.r1';
      await harness.accountDao.update(account.copyWith(secretRef: orphanRef));
      harness.storage.data.remove(
        MfaSecretStore.rotationJournalKeyOf(account.id),
      );
      harness.storage.data[legacyRef] = oldSecret;

      final report = await harness.accountService.repairOnStartup();

      expect(report.needsRepair, contains(account.id));
      expect(report.recovered, isEmpty);
      expect(report.markedMissing, isEmpty);

      final reloaded = await harness.accountDao.findById(account.id);
      expect(
        reloaded!.storageStatus,
        MfaStorageStatus.error,
        reason: '无法确认一致性时不得标记 active',
      );
      expect(reloaded.canGenerateCode, isFalse);
      expect(
        harness.storage.data.containsKey(legacyRef),
        isTrue,
        reason: '旧密钥可能仍然有效，不能删除',
      );
    });
  });

  group('F05 并发竞争与过期对象保护', () {
    Future<List<String>> rotatedRefs() async {
      final rotated = RegExp(r'\.r\d');
      return harness.storage.data.keys
          .where(
            (key) => key.startsWith('mfa.secret.v1.') && rotated.hasMatch(key),
          )
          .toList(growable: false);
    }

    test('上一次轮换未清理完成时拒绝再次替换（崩溃残留保护）', () async {
      final account = await createAccount();
      // 伪造一个未清理的临时引用，模拟上一次轮换异常退出。
      harness.storage.data[MfaSecretStore.pendingKeyOf(account.id)] = newSecret;

      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha1,
          digits: 6,
          periodSeconds: 30,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            AppErrorMessages.mfaReplaceInProgress,
          ),
        ),
      );
      // 元数据未被改动。
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
    });

    test('同一账号两次替换重叠：第二次被账号级互斥拒绝，第一次正常完成', () async {
      final account = await createAccount();
      // 让第一次替换停在「写临时引用」阶段，制造真实的并发窗口。
      harness.storage.openGate('.pending');
      final first = harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha256,
        digits: 8,
        periodSeconds: 60,
      );
      await harness.storage.entered.future;

      // 第二次与第一次的初始检查重叠，必须被拒绝而不是覆盖临时引用。
      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: oldSecret,
          algorithm: MfaAlgorithm.sha1,
          digits: 6,
          periodSeconds: 30,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            AppErrorMessages.mfaReplaceInProgress,
          ),
        ),
      );

      harness.storage.release();
      final updated = await first;
      expect(updated.secretRef, contains('.r'));
      expect(harness.storage.data[updated.secretRef], newSecret);
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, updated.secretRef);
      expect(reloaded.algorithm, MfaAlgorithm.sha256);
    });

    test('替换期间被锁定：补偿清理新引用，旧密钥与旧参数仍可用', () async {
      final account = await createAccount();
      harness.storage.openGate('.pending');
      final future = harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha256,
        digits: 8,
        periodSeconds: 60,
      );
      await harness.storage.entered.future;

      // 用户切走应用：空闲/后台锁定让会话代际变化。
      harness.lockService.lock();
      harness.storage.release();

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
      expect(await rotatedRefs(), isEmpty, reason: '锁定后不得留下新引用');
      expect(
        harness.storage.data.containsKey(
          MfaSecretStore.pendingKeyOf(account.id),
        ),
        isFalse,
      );
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded!.secretRef, account.secretRef);
      expect(reloaded.algorithm, MfaAlgorithm.sha1);
      expect(harness.storage.data[account.secretRef], oldSecret);
    });

    test('替换期间账号被删除：不写入任何引用，报账号已删除', () async {
      final account = await createAccount();
      harness.storage.openGate('.pending');
      final future = harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      await harness.storage.entered.future;

      await harness.accountDao.delete(account.id);
      harness.storage.release();

      await expectLater(
        future,
        throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            AppErrorMessages.mfaAccountDeleted,
          ),
        ),
      );
      expect(await rotatedRefs(), isEmpty);
      expect(await harness.accountDao.findById(account.id), isNull);
    });

    test('过期账号对象不会覆盖已完成的修改', () async {
      final account = await createAccount();
      // 另一个入口（编辑页）先完成了一次改名。
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await harness.accountService.updateMetadata(
        account: account,
        accountName: 'renamed@example.com',
        issuer: 'GitHub',
        categoryId: account.categoryId,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );

      await expectLater(
        harness.accountService.replaceSecret(
          account: account,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha256,
          digits: 8,
          periodSeconds: 60,
        ),
        throwsA(
          isA<AppException>().having(
            (error) => error.code,
            'code',
            AppErrorMessages.mfaReplaceStale,
          ),
        ),
      );

      expect(await rotatedRefs(), isEmpty);
      final reloaded = await harness.accountDao.findById(account.id);
      expect(
        reloaded!.accountName,
        'renamed@example.com',
        reason: '不得用旧对象覆盖新修改',
      );
      expect(reloaded.secretRef, account.secretRef);
      expect(harness.storage.data[account.secretRef], oldSecret);
    });

    test('不同账号的替换互不阻塞', () async {
      final first = await createAccount();
      final second = await harness.accountService.create(
        MfaAccountDraft(
          secret: oldSecret,
          issuer: 'GitLab',
          accountName: 'backup@example.com',
        ),
      );

      final results = await Future.wait(<Future<MfaAccount>>[
        harness.accountService.replaceSecret(
          account: first,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha1,
          digits: 6,
          periodSeconds: 30,
        ),
        harness.accountService.replaceSecret(
          account: second,
          secret: newSecret,
          algorithm: MfaAlgorithm.sha256,
          digits: 8,
          periodSeconds: 60,
        ),
      ]);

      expect(results.every((item) => item.secretRef.contains('.r')), isTrue);
      expect(results[0].secretRef, isNot(results[1].secretRef));
    });

    test('轮换引用包含唯一 operationId，不会因时间戳相同而重名', () async {
      final account = await createAccount();
      final first = await harness.accountService.replaceSecret(
        account: account,
        secret: newSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      final second = await harness.accountService.replaceSecret(
        account: first,
        secret: oldSecret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );

      expect(first.secretRef, isNot(second.secretRef));
      expect(harness.storage.data[second.secretRef], oldSecret);
    });
  });
}
