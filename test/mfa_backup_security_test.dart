import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/constants/app_constants.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/core/security/biometric_service.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/services/secure_storage_service.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/authenticator/data/dao/asset_mfa_relation_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_account_dao.dart';
import 'package:zodiac/features/authenticator/data/dao/mfa_category_dao.dart';
import 'package:zodiac/features/authenticator/data/models/mfa_account.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_account_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_backup_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_category_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_lock_service.dart';
import 'package:zodiac/features/authenticator/domain/services/mfa_secret_store.dart';
import 'package:zodiac/features/authenticator/domain/services/totp_service.dart';

class _MemoryStorage extends SecureStorageService {
  final Map<String, String> data = <String, String>{};

  @override
  Future<String?> read(String key) async => data[key];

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

class _Clock {
  DateTime now = DateTime(2026, 12, 6, 12);

  /// 单调流逝时间：`MfaLockService` 用单调时钟计算会话时长，
  /// 测试推进「系统时间」时必须同步推进它，否则模拟不到会话老化。
  Duration elapsed = Duration.zero;

  DateTime call() => now;

  void advance(Duration duration) {
    now = now.add(duration);
    elapsed += duration;
  }
}

class _OkAuthenticator implements LocalAuthenticator {
  @override
  Future<LocalAuthAvailability> availability() async =>
      LocalAuthAvailability.available;

  @override
  Future<LocalAuthResult> authenticate({required String reason}) async =>
      const LocalAuthResult(LocalAuthOutcome.success);
}

/// 收藏写入失败的账号服务，用于验证「收藏失败不等于恢复失败」。
class _FavoriteFailingAccountService extends MfaAccountService {
  _FavoriteFailingAccountService({
    required super.accountDao,
    required super.relationDao,
    required super.categoryService,
    required super.secretStore,
    required super.lockService,
    required super.totpService,
  });

  @override
  Future<void> toggleFavorite(MfaAccount account, bool favorite) async {
    throw const AppException(AppErrorType.unknown, '模拟收藏写入失败');
  }
}

class _Harness {
  _Harness({
    required this.directory,
    required this.database,
    required this.storage,
    required this.clock,
    required this.lockService,
    required this.secretStore,
    required this.accountService,
    required this.backupService,
    required this.accountDao,
    required this.categoryService,
    required this.relationDao,
    required this.encryption,
  });

  final Directory directory;
  final AppDatabase database;
  final _MemoryStorage storage;
  final _Clock clock;
  final MfaLockService lockService;
  final MfaSecretStore secretStore;
  final MfaAccountService accountService;
  final MfaBackupService backupService;
  final MfaAccountDao accountDao;
  final MfaCategoryService categoryService;
  final AssetMfaRelationDao relationDao;
  final EncryptionService encryption;

  Future<void> dispose() async {
    await database.close();
    lockService.dispose();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

Future<_Harness> _createHarness({bool failFavorite = false}) async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();
  final directory = await Directory.systemTemp.createTemp('zodiac_mfa_backup2');
  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: p.join(directory.path, 'mfa.db'),
  );
  final accountDao = MfaAccountDao(database.db);
  final relationDao = AssetMfaRelationDao(database.db);
  final categoryService = MfaCategoryService(dao: MfaCategoryDao(database.db));
  final storage = _MemoryStorage();
  final clock = _Clock();
  final lockService = MfaLockService(
    authenticator: _OkAuthenticator(),
    idleSeconds: 0,
    clock: clock.call,
    monotonicClock: () => clock.elapsed,
  );
  final secretStore = MfaSecretStore(
    secureStorage: storage,
    lockService: lockService,
  );
  final totpService = TotpService();
  final encryption = EncryptionService();
  final MfaAccountService accountService = failFavorite
      ? _FavoriteFailingAccountService(
          accountDao: accountDao,
          relationDao: relationDao,
          categoryService: categoryService,
          secretStore: secretStore,
          lockService: lockService,
          totpService: totpService,
        )
      : MfaAccountService(
          accountDao: accountDao,
          relationDao: relationDao,
          categoryService: categoryService,
          secretStore: secretStore,
          lockService: lockService,
          totpService: totpService,
        );
  final backupService = MfaBackupService(
    accountService: accountService,
    secretStore: secretStore,
    lockService: lockService,
    fileStorage: FileStorageService(root: directory),
    encryptionService: encryption,
  );
  return _Harness(
    directory: directory,
    database: database,
    storage: storage,
    clock: clock,
    lockService: lockService,
    secretStore: secretStore,
    accountService: accountService,
    backupService: backupService,
    accountDao: accountDao,
    categoryService: categoryService,
    relationDao: relationDao,
    encryption: encryption,
  );
}

void main() {
  const secret = 'JBSWY3DPEHPK3PXP';
  const password = 'Strong-Passw0rd!';

  late _Harness harness;

  setUp(() async {
    // 导入摘要与降级原因按当前界面语言生成，这里固定简体中文断言文案。
    AppL10n.debugLocale = const Locale('zh');
    harness = await _createHarness();
  });

  tearDown(() async {
    await harness.dispose();
  });

  Future<MfaAccount> seedAccount({String? accountSecret}) async {
    final account = await harness.accountService.create(
      MfaAccountDraft(
        secret: accountSecret ?? secret,
        issuer: 'GitHub',
        accountName: 'ops@example.com',
      ),
    );
    await harness.lockService.unlock();
    return account;
  }

  group('加密参数', () {
    test('新备份使用当前迭代次数，且参数随文件头保存', () {
      final encrypted = harness.encryption.encrypt(
        plaintext: utf8.encode('hello'),
        password: password,
      );
      expect(
        encrypted.header.iterations,
        AppConstants.backupKdfIterationsCurrent,
      );
      expect(encrypted.header.iterations, greaterThan(120000));
      expect(base64Decode(encrypted.header.saltBase64).length, 16);
      expect(base64Decode(encrypted.header.nonceBase64).length, 12);
      expect(base64Decode(encrypted.tagBase64).length, 16);
    });

    test('历史 120000 次迭代的备份仍可按文件头参数解密', () {
      final plaintext = utf8.encode('legacy payload');
      final legacy = harness.encryption.encrypt(
        plaintext: plaintext,
        password: password,
        iterations: 120000,
      );
      expect(legacy.header.iterations, 120000);
      final decoded = harness.encryption.decrypt(
        payload: legacy,
        password: password,
      );
      expect(utf8.decode(decoded), 'legacy payload');
    });

    test('迭代次数过低的文件被拒绝解析', () {
      final encrypted = harness.encryption.encrypt(
        plaintext: utf8.encode('x'),
        password: password,
        iterations: AppConstants.backupKdfMinIterations - 1,
      );
      expect(
        () =>
            harness.encryption.decrypt(payload: encrypted, password: password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('密码派生参数'),
          ),
        ),
      );
    });

    test('迭代次数过高的文件被拒绝解析（防 DoS）', () {
      final header = EncryptionHeader(
        iterations: AppConstants.backupKdfMaxIterations + 1,
        saltBase64: base64Encode(List<int>.filled(16, 1)),
        nonceBase64: base64Encode(List<int>.filled(12, 2)),
      );
      expect(
        () => harness.encryption.decrypt(
          payload: EncryptedPayload(
            header: header,
            ciphertextBase64: base64Encode(<int>[1, 2, 3]),
            tagBase64: base64Encode(List<int>.filled(16, 3)),
          ),
          password: password,
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('Salt 长度非法时拒绝解密', () {
      final valid = harness.encryption.encrypt(
        plaintext: utf8.encode('x'),
        password: password,
      );
      final tampered = EncryptedPayload(
        header: EncryptionHeader(
          iterations: valid.header.iterations,
          saltBase64: base64Encode(<int>[1, 2, 3]),
          nonceBase64: valid.header.nonceBase64,
        ),
        ciphertextBase64: valid.ciphertextBase64,
        tagBase64: valid.tagBase64,
      );
      expect(
        () => harness.encryption.decrypt(payload: tampered, password: password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('密码错误或文件已损坏'),
          ),
        ),
      );
    });
  });

  group('MFA 备份恢复的部分成功', () {
    test('非法条目预校验失败，合法条目正常恢复且可生成验证码', () async {
      await seedAccount();
      final file = await harness.backupService.export(
        password: password,
        fileName: 'source',
      );
      final document =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;

      // 伪造一份包含非法密钥的备份：需要重新加密才能通过认证。
      final sourcePayload = harness.encryption.decrypt(
        payload: EncryptedPayload(
          header: EncryptionHeader.fromJson(
            (document['encryption'] as Map).cast<String, Object?>(),
          ),
          ciphertextBase64: document['ciphertext'] as String,
          tagBase64: document['authentication_tag'] as String,
        ),
        password: password,
        aad: _aadOf(document),
      );
      final accounts =
          (jsonDecode(utf8.decode(sourcePayload)) as Map)['accounts'] as List;
      final broken = Map<String, Object?>.from(accounts.first as Map)
        ..['secret'] = 'not-base32!!';
      final valid = Map<String, Object?>.from(accounts.first as Map);
      final payload = utf8.encode(
        jsonEncode(<String, Object?>{
          'accounts': <Object?>[broken, valid],
        }),
      );
      final createdAt = DateTime.now();
      final encrypted = harness.encryption.encrypt(
        plaintext: payload,
        password: password,
        aad: _aad(
          formatVersion: AppConstants.mfaBackupFormatVersion,
          createdAt: createdAt,
          accountCount: 2,
        ),
      );
      final doc = <String, Object?>{
        'format': 'ops_backup',
        'format_version': AppConstants.mfaBackupFormatVersion,
        'backup_type': 'mfa_encrypted',
        'app_version': AppConstants.appVersion,
        'created_at': DateTimeUtils.toUtcMs(createdAt),
        'account_count': 2,
        'encryption': encrypted.header.toJson(),
        'ciphertext': encrypted.ciphertextBase64,
        'authentication_tag': encrypted.tagBase64,
      };
      final mixed = File(p.join(harness.directory.path, 'mixed.opsmfa'));
      await mixed.writeAsString(jsonEncode(doc));

      final target = await _createHarness();
      addTearDown(() async => target.dispose());
      await target.lockService.unlock();
      final result = await target.backupService.import(
        file: mixed,
        password: password,
      );

      expect(result.imported, 1);
      expect(result.failed, 1);
      expect(result.partial, isTrue);
      expect(result.summary, contains('失败 1 个'));

      // 失败条目不得留下孤立元数据或密钥。
      expect(await target.accountDao.countAll(), 1);
      final accountsAfter = await target.accountService.all();
      expect(accountsAfter.length, 1);
      final window = await target.accountService.generateWindow(
        accountsAfter.first,
      );
      expect(window.code.length, 6);
      expect(
        target.storage.data.values.where((value) => value == 'not-base32!!'),
        isEmpty,
      );
    });

    test('收藏状态写入失败只记为警告，不影响账号恢复成功', () async {
      await harness.accountService.create(
        const MfaAccountDraft(secret: secret, accountName: 'ops'),
      );
      final account = (await harness.accountService.all()).first;
      await harness.accountService.toggleFavorite(account, true);
      await harness.lockService.unlock();
      final file = await harness.backupService.export(
        password: password,
        fileName: 'favorite',
      );

      final target = await _createHarness(failFavorite: true);
      addTearDown(() async => target.dispose());
      await target.lockService.unlock();
      final result = await target.backupService.import(
        file: file,
        password: password,
      );

      expect(result.imported, 1);
      expect(result.failed, 0);
      expect(result.favoriteWarnings, 1);
      expect(result.partial, isTrue);
      // 账号本身可用。
      final restored = await target.accountService.all();
      final window = await target.accountService.generateWindow(restored.first);
      expect(window.code.length, 6);
    });

    test('不覆盖已存在的有效密钥（重复导入跳过）', () async {
      await seedAccount();
      final file = await harness.backupService.export(
        password: password,
        fileName: 'dup',
      );
      final existing = (await harness.accountService.all()).first;
      final existingRef = existing.secretRef;
      final existingSecret = harness.storage.data[existingRef];

      final result = await harness.backupService.import(
        file: file,
        password: password,
      );
      expect(result.imported, 0);
      expect(result.skippedDuplicates, 1);

      final after = (await harness.accountService.all()).first;
      expect(after.id, existing.id);
      expect(after.secretRef, existingRef);
      expect(harness.storage.data[existingRef], existingSecret);
      expect(await harness.accountDao.countAll(), 1);
    });
  });

  group('导出身份验证边界', () {
    test('会话不新鲜时拒绝导出全部密钥', () async {
      await seedAccount();
      // 仍在解锁状态（idleSeconds=0），但已超过「新鲜验证」窗口。
      harness.clock.advance(
        MfaLockService.freshAuthWindow + const Duration(seconds: 5),
      );
      expect(harness.lockService.isUnlocked, isTrue);
      expect(harness.lockService.hasFreshAuthentication, isFalse);

      await expectLater(
        harness.backupService.export(password: password, fileName: 'x'),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('重新验证身份'),
          ),
        ),
      );
    });

    test('重新验证后可正常导出', () async {
      await seedAccount();
      harness.clock.advance(
        MfaLockService.freshAuthWindow + const Duration(seconds: 5),
      );
      final auth = await harness.lockService.reauthenticate();
      expect(auth.isSuccess, isTrue);
      final file = await harness.backupService.export(
        password: password,
        fileName: 'fresh',
      );
      expect(await file.exists(), isTrue);
    });
  });
}

List<int> _aad({
  required int formatVersion,
  required DateTime createdAt,
  required int accountCount,
}) {
  return utf8.encode(
    'ops_backup|$formatVersion|mfa_encrypted|${AppConstants.appVersion}|'
    '${DateTimeUtils.toUtcMs(createdAt)}|$accountCount',
  );
}

List<int> _aadOf(Map<String, dynamic> document) {
  return _aad(
    formatVersion: (document['format_version'] as num).toInt(),
    createdAt: DateTimeUtils.fromUtcMs((document['created_at'] as num).toInt()),
    accountCount: (document['account_count'] as num).toInt(),
  );
}
