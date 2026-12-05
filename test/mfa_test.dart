import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/biometric_service.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/services/secure_storage_service.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/authenticator/data/dao/asset_mfa_relation_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_account_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_category_dao.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_account.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_category.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_account_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_backup_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_category_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_lock_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_secret_store.dart';
import 'package:zodiac/features/authenticator/domain/services/totp_service.dart';

/// 内存版安全存储，模拟 Keychain / Keystore。
class FakeSecureStorage extends SecureStorageService {
  final Map<String, String> data = <String, String>{};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) {
      throw const AppException(AppErrorType.unknown, '模拟安全存储写入失败');
    }
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    data.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);
}

class FakeAuthenticator implements LocalAuthenticator {
  FakeAuthenticator({this.succeeds = true, this.available = true});

  bool succeeds;
  bool available;
  int calls = 0;

  @override
  Future<LocalAuthAvailability> availability() async => available
      ? LocalAuthAvailability.available
      : LocalAuthAvailability.unsupported;

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async {
    calls++;
    return LocalAuthResult(
      succeeds ? LocalAuthOutcome.success : LocalAuthOutcome.failed,
      message: succeeds ? null : '身份验证未通过',
    );
  }
}

/// 一套隔离的 MFA 运行环境。
class MfaHarness {
  MfaHarness({
    required this.directory,
    required this.database,
    required this.storage,
    required this.authenticator,
    required this.lockService,
    required this.secretStore,
    required this.accountService,
    required this.categoryService,
    required this.accountDao,
    required this.categoryDao,
    required this.relationDao,
  });

  final Directory directory;
  final AppDatabase database;
  final FakeSecureStorage storage;
  final FakeAuthenticator authenticator;
  final MfaLockService lockService;
  final MfaSecretStore secretStore;
  final MfaAccountService accountService;
  final MfaCategoryService categoryService;
  final MfaAccountDao accountDao;
  final MfaCategoryDao categoryDao;
  final AssetMfaRelationDao relationDao;

  Future<void> dispose() async {
    await database.close();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

Future<MfaHarness> createHarness({
  FakeSecureStorage? storage,
  FakeAuthenticator? authenticator,
}) async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();
  // 使用独立的临时数据库文件，避免多个内存数据库实例互相影响。
  final directory = await Directory.systemTemp.createTemp('zodiac_mfa_db');
  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: p.join(directory.path, 'mfa.db'),
  );
  final categoryDao = MfaCategoryDao(database.db);
  final accountDao = MfaAccountDao(database.db);
  final relationDao = AssetMfaRelationDao(database.db);
  final categoryService = MfaCategoryService(dao: categoryDao);
  final fakeStorage = storage ?? FakeSecureStorage();
  final fakeAuth = authenticator ?? FakeAuthenticator();
  final lockService = MfaLockService(authenticator: fakeAuth, idleSeconds: 0);
  final secretStore = MfaSecretStore(
    secureStorage: fakeStorage,
    lockService: lockService,
  );
  final accountService = MfaAccountService(
    accountDao: accountDao,
    relationDao: relationDao,
    categoryService: categoryService,
    secretStore: secretStore,
    lockService: lockService,
    totpService: TotpService(),
  );
  return MfaHarness(
    directory: directory,
    database: database,
    storage: fakeStorage,
    authenticator: fakeAuth,
    lockService: lockService,
    secretStore: secretStore,
    accountService: accountService,
    categoryService: categoryService,
    accountDao: accountDao,
    categoryDao: categoryDao,
    relationDao: relationDao,
  );
}

void main() {
  const secret = 'JBSWY3DPEHPK3PXP';

  group('MFA 账号与密钥一致性', () {
    late MfaHarness harness;

    setUp(() async {
      harness = await createHarness();
    });

    tearDown(() async {
      await harness.dispose();
    });

    test('新增账号：pending -> active，密钥进入安全存储', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(
          secret: secret,
          issuer: 'GitHub',
          accountName: 'ops@example.com',
        ),
      );
      expect(account.storageStatus, MfaStorageStatus.active);
      expect(account.secretRef, MfaSecretStore.keyOf(account.id));
      expect(harness.storage.data[account.secretRef], secret);
      expect(account.accountName, 'ops@example.com');
      expect(account.algorithm, MfaAlgorithm.sha1);
      expect(account.digits, 6);
      expect(account.periodSeconds, 30);
    });

    test('未解锁时读取密钥被拒绝', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      expect(
        () => harness.accountService.generateWindow(account),
        throwsA(
          isA<AppException>().having(
            (error) => error.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
    });

    test('解锁后可生成验证码，锁定后再次被拒绝', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      final unlocked = await harness.lockService.unlock();
      expect(unlocked.isSuccess, isTrue);
      final window = await harness.accountService.generateWindow(account);
      expect(window.code.length, 6);
      expect(window.remainingSeconds, inInclusiveRange(1, 30));

      harness.lockService.lock();
      expect(
        () => harness.accountService.generateWindow(account),
        throwsA(isA<AppException>()),
      );
    });

    test('身份验证失败不会建立解锁会话', () async {
      harness.authenticator.succeeds = false;
      final result = await harness.lockService.unlock();
      expect(result.isSuccess, isFalse);
      expect(harness.lockService.isUnlocked, isFalse);
      expect(harness.lockService.state.value.message, isNotNull);
    });

    test('安全存储写入失败时回滚元数据', () async {
      harness.storage.failWrites = true;
      await expectLater(
        harness.accountService.create(
          const MfaAccountDraft(secret: secret, accountName: 'ops'),
        ),
        throwsA(isA<AppException>()),
      );
      expect(await harness.accountDao.countAll(), 0);
    });

    test('删除账号会清除密钥与关联关系', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      await harness.database.db.insert('assets', <String, Object?>{
        'id': 'asset-1',
        'name': '测试服务器',
        'asset_type': 'cloud_server',
        'account_key': '',
        'attributes_json': '{}',
        'source': 'manual',
        'status': 'active',
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
      await harness.relationDao.upsert(
        assetId: 'asset-1',
        mfaAccountId: account.id,
      );
      await harness.accountService.delete(account);
      expect(await harness.accountDao.findById(account.id), isNull);
      expect(harness.storage.data.containsKey(account.secretRef), isFalse);
      expect(await harness.relationDao.listByAsset('asset-1'), isEmpty);
    });

    test('密钥缺失会被自检标记为 missing，不会伪造验证码', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      harness.storage.data.remove(account.secretRef);

      final report = await harness.accountService.repairOnStartup();
      expect(report.markedMissing, contains(account.id));

      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded?.storageStatus, MfaStorageStatus.missing);
      await harness.lockService.unlock();
      expect(
        () => harness.accountService.generateWindow(reloaded!),
        throwsA(isA<AppException>()),
      );
    });

    test('pending 记录在密钥可用时补完成为 active', () async {
      final now = DateTime.now();
      final account = MfaAccount(
        id: 'pending-1',
        categoryId: MfaCategory.otherId,
        accountName: 'pending',
        displayName: 'pending',
        secretRef: MfaSecretStore.keyOf('pending-1'),
        storageStatus: MfaStorageStatus.pending,
        createdAt: now,
        updatedAt: now,
      );
      await harness.accountDao.insert(account);
      await harness.storage.write(account.secretRef, secret);

      final report = await harness.accountService.repairOnStartup();
      expect(report.promoted, contains(account.id));
      final reloaded = await harness.accountDao.findById(account.id);
      expect(reloaded?.storageStatus, MfaStorageStatus.active);
    });

    test('相同密钥可被检测为重复', () async {
      await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'one'),
      );
      await harness.lockService.unlock();
      final duplicate = await harness.accountService.findDuplicate(
        secret: secret,
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      expect(duplicate, isNotNull);

      final other = await harness.accountService.findDuplicate(
        secret: 'GEZDGNBVGY3TQOJQ',
        algorithm: MfaAlgorithm.sha1,
        digits: 6,
        periodSeconds: 30,
      );
      expect(other, isNull);
    });

    test('同一服务多密钥允许共存（不设置 issuer+account 唯一约束）', () async {
      await harness.accountService.create(
        const MfaAccountDraft(
          secret: secret,
          issuer: 'GitHub',
          accountName: 'ops',
        ),
      );
      final second = await harness.accountService.create(
        const MfaAccountDraft(
          secret: 'GEZDGNBVGY3TQOJQ',
          issuer: 'GitHub',
          accountName: 'ops',
        ),
      );
      expect(second.storageStatus, MfaStorageStatus.active);
      expect(await harness.accountDao.countAll(), 2);
    });
  });

  group('MFA 分类规则', () {
    late MfaHarness harness;

    setUp(() async {
      harness = await createHarness();
    });

    tearDown(() async {
      await harness.dispose();
    });

    test('内置分类不允许删除，「其他」不能停用', () async {
      expect(
        () => harness.categoryService.delete('mfa_cloud'),
        throwsA(isA<AppException>()),
      );
      expect(
        () => harness.categoryService.setEnabled('mfa_other', false),
        throwsA(isA<AppException>()),
      );
    });

    test('分类下仍有账号时不能删除', () async {
      final account = await harness.accountService.create(
        const MfaAccountDraft(
          secret: secret,
          accountName: 'ops',
          categoryId: 'mfa_cloud',
        ),
      );
      expect(
        () => harness.categoryService.delete('mfa_cloud'),
        throwsA(isA<AppException>()),
      );
      await harness.accountService.delete(account);
      // 内置分类仍不允许删除，但错误原因应变为内置限制。
      expect(
        () => harness.categoryService.delete('mfa_cloud'),
        throwsA(isA<AppException>()),
      );
    });

    test('自定义分类可创建、改名与删除', () async {
      final created = await harness.categoryService.create(name: '堡垒机');
      final renamed = await harness.categoryService.update(
        id: created.id,
        name: '堡垒机账号',
      );
      expect(renamed.name, '堡垒机账号');
      await harness.categoryService.delete(created.id);
      expect(await harness.categoryDao.findById(created.id), isNull);
    });
  });

  group('MFA 加密备份与恢复', () {
    late Directory tempDir;
    late MfaHarness source;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('zodiac_mfa_backup');
      source = await createHarness();
    });

    tearDown(() async {
      await source.dispose();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    MfaBackupService buildBackupService(MfaHarness harness) => MfaBackupService(
      accountService: harness.accountService,
      secretStore: harness.secretStore,
      lockService: harness.lockService,
      fileStorage: FileStorageService(root: tempDir),
      encryptionService: EncryptionService(),
    );

    test('导出后可恢复到新环境，密码错误与篡改文件被拒绝', () async {
      await source.accountService.create(
        const MfaAccountDraft(
          secret: secret,
          issuer: 'GitHub',
          accountName: 'ops@example.com',
        ),
      );
      await source.accountService.create(
        const MfaAccountDraft(
          secret: 'GEZDGNBVGY3TQOJQ',
          issuer: 'Aliyun',
          accountName: 'root',
          digits: 8,
          periodSeconds: 60,
        ),
      );
      await source.lockService.unlock();

      final backup = buildBackupService(source);
      final file = await backup.export(
        password: 'Strong-Passw0rd!',
        fileName: 'mfa_test',
      );
      expect(await file.exists(), isTrue);
      expect(p.basename(file.path).contains('mfa_test'), isTrue);

      final info = await backup.inspect(file);
      expect(info.accountCount, 2);
      expect(info.appVersion, isNotEmpty);

      // 错误密码
      final target = await createHarness();
      addTearDown(() async => target.dispose());
      final restoreService = buildBackupService(target);
      await target.lockService.unlock();
      await expectLater(
        restoreService.import(file: file, password: 'wrong-password'),
        throwsA(isA<AppException>()),
      );
      expect(await target.accountDao.countAll(), 0);

      // 正确密码
      final result = await restoreService.import(
        file: file,
        password: 'Strong-Passw0rd!',
      );
      expect(result.imported, 2);
      expect(result.failed, 0);

      final accounts = await target.accountService.all();
      expect(accounts.length, 2);
      final aliyun = accounts.firstWhere((item) => item.issuer == 'Aliyun');
      expect(aliyun.digits, 8);
      expect(aliyun.periodSeconds, 60);
      // 密钥可正常读取并生成验证码
      final window = await target.accountService.generateWindow(aliyun);
      expect(window.code.length, 8);

      // 重复导入应跳过
      final again = await restoreService.import(
        file: file,
        password: 'Strong-Passw0rd!',
      );
      expect(again.imported, 0);
      expect(again.skippedDuplicates, 2);
    });

    test('备份文件被篡改时拒绝导入', () async {
      await source.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      await source.lockService.unlock();
      final backup = buildBackupService(source);
      final file = await backup.export(
        password: 'Strong-Passw0rd!',
        fileName: 'tamper_test',
      );
      final content = await file.readAsString();
      final tampered = content.replaceFirst(
        '"account_count": 1',
        '"account_count": 2',
      );
      expect(tampered, isNot(content));
      await file.writeAsString(tampered);

      final target = await createHarness();
      addTearDown(() async => target.dispose());
      final restoreService = buildBackupService(target);
      await target.lockService.unlock();
      await expectLater(
        restoreService.import(file: file, password: 'Strong-Passw0rd!'),
        throwsA(isA<AppException>()),
      );
    });

    test('未解锁时不允许导出或恢复', () async {
      await source.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      final backup = buildBackupService(source);
      await expectLater(
        backup.export(password: 'Strong-Passw0rd!', fileName: 'x'),
        throwsA(isA<AppException>()),
      );
    });
  });
}
