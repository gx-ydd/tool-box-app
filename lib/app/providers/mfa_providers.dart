import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/authenticator/domain/services/mfa_account_service.dart';
import '../../features/authenticator/domain/services/mfa_backup_service.dart';
import '../../features/authenticator/domain/services/mfa_category_service.dart';
import '../../features/authenticator/domain/services/mfa_lock_service.dart';
import '../../features/authenticator/domain/services/mfa_secret_store.dart';
import '../../features/authenticator/domain/services/totp_service.dart';
import 'core_providers.dart';
import 'database_providers.dart';

/// MFA 模块装配。
///
/// 安全边界（见 `features/authenticator/AGENTS.md`）：
/// - 明文密钥只经 [MfaSecretStore] 读取，且必须先通过 [MfaLockService] 会话校验；
/// - 这两个 Provider **不得**被 `app_providers.dart` 之外的业务模块直接引用；
/// - 不提供任何面向 AI 的通用密钥读取 Provider。
final Provider<TotpService> totpServiceProvider = Provider<TotpService>(
  (ref) => TotpService(),
);

/// MFA 锁定服务：解锁会话仅存在内存，UI 状态不能作为明文密钥访问依据。
///
/// 用 `ref.read` 读取空闲时长：设置变化由页面显式调用 `updateIdleSeconds`，
/// 避免设置变更导致 Provider 重建、内存解锁会话被意外丢弃（或产生重复定时器）。
final Provider<MfaLockService> mfaLockServiceProvider =
    Provider<MfaLockService>((ref) {
      final settings = ref.read(appSettingsServiceProvider);
      final service = MfaLockService(
        authenticator: ref.watch(localAuthenticatorProvider),
        idleSeconds: settings.mfaIdleLockSeconds,
      );
      ref.onDispose(service.dispose);
      return service;
    });

final Provider<MfaSecretStore> mfaSecretStoreProvider =
    Provider<MfaSecretStore>(
      (ref) => MfaSecretStore(
        secureStorage: ref.watch(secureStorageServiceProvider),
        lockService: ref.watch(mfaLockServiceProvider),
      ),
    );

final Provider<MfaCategoryService> mfaCategoryServiceProvider =
    Provider<MfaCategoryService>(
      (ref) => MfaCategoryService(dao: ref.watch(mfaCategoryDaoProvider)),
    );

final Provider<MfaAccountService> mfaAccountServiceProvider =
    Provider<MfaAccountService>(
      (ref) => MfaAccountService(
        accountDao: ref.watch(mfaAccountDaoProvider),
        relationDao: ref.watch(assetMfaRelationDaoProvider),
        categoryService: ref.watch(mfaCategoryServiceProvider),
        secretStore: ref.watch(mfaSecretStoreProvider),
        lockService: ref.watch(mfaLockServiceProvider),
        totpService: ref.watch(totpServiceProvider),
      ),
    );

final Provider<MfaBackupService> mfaBackupServiceProvider =
    Provider<MfaBackupService>(
      (ref) => MfaBackupService(
        accountService: ref.watch(mfaAccountServiceProvider),
        secretStore: ref.watch(mfaSecretStoreProvider),
        lockService: ref.watch(mfaLockServiceProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        encryptionService: ref.watch(encryptionServiceProvider),
      ),
    );
