import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/base32.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/asset_mfa_relation_dao.dart';
import '../../data/dao/mfa_account_dao.dart';
import '../../data/models/mfa_account.dart';
import '../../data/models/mfa_category.dart';
import 'mfa_category_service.dart';
import 'mfa_lock_service.dart';
import 'mfa_secret_store.dart';
import 'totp_service.dart';

/// 账号修复结果。
class MfaRepairReport {
  const MfaRepairReport({
    this.markedMissing = const <String>[],
    this.promoted = const <String>[],
    this.removed = const <String>[],
    this.failed = const <String>[],
  });

  /// 元数据存在但密钥缺失的账号 ID。
  final List<String> markedMissing;

  /// pending 状态补完成为 active 的账号 ID。
  final List<String> promoted;

  /// 完成删除清理的账号 ID。
  final List<String> removed;

  /// 修复失败的账号 ID。
  final List<String> failed;

  bool get hasIssues =>
      markedMissing.isNotEmpty ||
      promoted.isNotEmpty ||
      removed.isNotEmpty ||
      failed.isNotEmpty;
}

/// 新增 MFA 账号的入参。
class MfaAccountDraft {
  const MfaAccountDraft({
    required this.secret,
    required this.accountName,
    this.issuer = '',
    this.displayName,
    this.categoryId = MfaCategory.otherId,
    this.algorithm = MfaAlgorithm.sha1,
    this.digits = 6,
    this.periodSeconds = AppConstants.mfaDefaultPeriodSeconds,
    this.iconKey,
    this.color,
    this.notes,
    this.sourceType = MfaSourceType.manual,
  });

  final String secret;
  final String issuer;
  final String accountName;
  final String? displayName;
  final String categoryId;
  final MfaAlgorithm algorithm;
  final int digits;
  final int periodSeconds;
  final String? iconKey;
  final String? color;
  final String? notes;
  final MfaSourceType sourceType;
}

/// MFA 账号业务服务。
///
/// 跨存储一致性流程：
/// 新增：写入 pending 元数据 → 写安全存储 → 校验可用 → 置为 active；
/// 删除：标记 deleting → 删除密钥 → 确认 → 删除元数据与关联。
/// 任一步失败都会补偿清理或保留可恢复状态，绝不产生「假验证码」。
class MfaAccountService {
  MfaAccountService({
    required MfaAccountDao accountDao,
    required AssetMfaRelationDao relationDao,
    required MfaCategoryService categoryService,
    required MfaSecretStore secretStore,
    required MfaLockService lockService,
    required TotpService totpService,
  }) : _accountDao = accountDao,
       _relationDao = relationDao,
       _categoryService = categoryService,
       _secretStore = secretStore,
       _lockService = lockService,
       _totpService = totpService;

  final MfaAccountDao _accountDao;
  final AssetMfaRelationDao _relationDao;
  final MfaCategoryService _categoryService;
  final MfaSecretStore _secretStore;
  final MfaLockService _lockService;
  final TotpService _totpService;

  static const int maxAccountNameLength = 120;

  Future<List<MfaAccount>> all() => _accountDao.listAll();

  Future<List<MfaAccount>> byCategory(String categoryId) =>
      _accountDao.listByCategory(categoryId);

  Future<List<MfaAccount>> byAsset(String assetId) =>
      _accountDao.listByAsset(assetId);

  Future<List<MfaAccount>> search(String keyword) =>
      _accountDao.search(keyword);

  Future<MfaAccount?> findById(String id) => _accountDao.findById(id);

  Future<int> count() => _accountDao.countAll();

  /// 新增账号。
  Future<MfaAccount> create(MfaAccountDraft draft) async {
    final normalizedSecret = _validateSecret(draft.secret);
    final accountName = _validateAccountName(draft.accountName);
    _validateOtpParams(draft.digits, draft.periodSeconds);
    final category = await _categoryService.requireEnabled(draft.categoryId);

    final now = DateTime.now();
    final id = IdUtils.next();
    final account = MfaAccount(
      id: id,
      categoryId: category.id,
      issuer: draft.issuer.trim(),
      accountName: accountName,
      displayName: _resolveDisplayName(
        draft.displayName,
        draft.issuer,
        accountName,
      ),
      secretRef: MfaSecretStore.keyOf(id),
      algorithm: draft.algorithm,
      digits: draft.digits,
      periodSeconds: draft.periodSeconds,
      iconKey: draft.iconKey,
      color: draft.color,
      notes: draft.notes?.trim().isEmpty ?? true ? null : draft.notes!.trim(),
      sourceType: draft.sourceType,
      storageStatus: MfaStorageStatus.pending,
      sortOrder: await _accountDao.nextSortOrder(),
      createdAt: now,
      updatedAt: now,
    );

    await _accountDao.insert(account);
    try {
      await _secretStore.write(id, normalizedSecret);
      final stored = await _secretStore.exists(id);
      if (!stored) {
        throw const AppException(AppErrorType.unknown, '密钥写入后校验失败');
      }
      final active = account.copyWith(
        storageStatus: MfaStorageStatus.active,
        updatedAt: DateTime.now(),
      );
      await _accountDao.update(active);
      return active;
    } on Object catch (error) {
      // 补偿：清理可能已写入的密钥与元数据，避免留下 pending 残影。
      await _secretStore.delete(id);
      await _accountDao.delete(id);
      LoggerUtils.w('新增 MFA 账号失败，已回滚：$error');
      if (error is AppException) rethrow;
      throw const AppException(AppErrorType.unknown, '保存验证器密钥失败，请检查系统安全存储后重试');
    }
  }

  /// 仅更新元数据；密钥不变。
  Future<MfaAccount> updateMetadata({
    required MfaAccount account,
    required String accountName,
    required String issuer,
    String? displayName,
    required String categoryId,
    required MfaAlgorithm algorithm,
    required int digits,
    required int periodSeconds,
    String? notes,
    bool? isFavorite,
    String? iconKey,
    String? color,
  }) async {
    final category = await _categoryService.requireEnabled(categoryId);
    _validateOtpParams(digits, periodSeconds);
    final name = _validateAccountName(accountName);
    final updated = account.copyWith(
      categoryId: category.id,
      issuer: issuer.trim(),
      accountName: name,
      displayName: _resolveDisplayName(displayName, issuer, name),
      algorithm: algorithm,
      digits: digits,
      periodSeconds: periodSeconds,
      notes: () => notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      isFavorite: isFavorite ?? account.isFavorite,
      iconKey: () => iconKey,
      color: () => color,
      updatedAt: DateTime.now(),
    );
    await _accountDao.update(updated);
    return updated;
  }

  /// 重新录入密钥（换手机、密钥错误等场景）。
  Future<MfaAccount> replaceSecret({
    required MfaAccount account,
    required String secret,
    required MfaAlgorithm algorithm,
    required int digits,
    required int periodSeconds,
  }) async {
    final normalizedSecret = _validateSecret(secret);
    _validateOtpParams(digits, periodSeconds);
    await _secretStore.write(account.id, normalizedSecret);
    final updated = account.copyWith(
      algorithm: algorithm,
      digits: digits,
      periodSeconds: periodSeconds,
      storageStatus: MfaStorageStatus.active,
      updatedAt: DateTime.now(),
    );
    await _accountDao.update(updated);
    return updated;
  }

  /// 删除账号：先标记 deleting，再清理密钥与关联关系。
  Future<void> delete(MfaAccount account) async {
    await _accountDao.updateStorageStatus(
      account.id,
      MfaStorageStatus.deleting,
    );
    try {
      await _secretStore.delete(account.id);
      await _relationDao.deleteByAccount(account.id);
      await _accountDao.delete(account.id);
    } on Object catch (error) {
      await _accountDao.updateStorageStatus(account.id, MfaStorageStatus.error);
      LoggerUtils.w('删除 MFA 账号失败：$error');
      throw const AppException(AppErrorType.unknown, '删除失败，本地密钥可能未清除，请重试');
    }
  }

  /// 生成当前验证码窗口。
  ///
  /// 每次都用设备真实时间重新计算；密钥读取受解锁会话保护。
  Future<TotpWindow> generateWindow(MfaAccount account) async {
    if (!account.canGenerateCode) {
      throw const AppException(
        AppErrorType.validation,
        '该账号的本地密钥缺失，无法生成验证码，请重新录入或从加密备份恢复',
      );
    }
    final secret = await _secretStore.read(account.id);
    final window = _totpService.generateWindow(
      secret: secret,
      algorithm: account.algorithm,
      digits: account.digits,
      periodSeconds: account.periodSeconds,
    );
    await _accountDao.markUsed(account.id);
    return window;
  }

  /// 重复检测：按密钥与算法参数比较（必须在解锁后执行）。
  Future<MfaAccount?> findDuplicate({
    required String secret,
    required MfaAlgorithm algorithm,
    required int digits,
    required int periodSeconds,
    String? excludeAccountId,
  }) async {
    final target = secret.replaceAll(RegExp(r'[\s\-=]'), '').toUpperCase();
    final accounts = await _accountDao.listAll();
    for (final account in accounts) {
      if (account.id == excludeAccountId) continue;
      if (account.algorithm != algorithm ||
          account.digits != digits ||
          account.periodSeconds != periodSeconds) {
        continue;
      }
      try {
        final stored = await _secretStore.read(account.id);
        if (stored.replaceAll(RegExp(r'[\s\-=]'), '').toUpperCase() == target) {
          return account;
        }
      } on AppException {
        continue;
      }
    }
    return null;
  }

  Future<void> toggleFavorite(MfaAccount account, bool favorite) async {
    await _accountDao.update(
      account.copyWith(isFavorite: favorite, updatedAt: DateTime.now()),
    );
  }

  Future<void> moveToCategory(MfaAccount account, String categoryId) async {
    final category = await _categoryService.requireEnabled(categoryId);
    await _accountDao.update(
      account.copyWith(categoryId: category.id, updatedAt: DateTime.now()),
    );
  }

  Future<void> reorder(List<String> orderedIds) =>
      _accountDao.reorder(orderedIds);

  /// App 启动自检：修复跨存储不一致状态。
  ///
  /// 不删除可能仍有效的密钥：只有 `deleting` 状态才会完成删除。
  Future<MfaRepairReport> repairOnStartup() async {
    final pending = <String>[];
    final promoted = <String>[];
    final removed = <String>[];
    final failed = <String>[];
    final missing = <String>[];

    final accounts = await _accountDao.listAll();
    for (final account in accounts) {
      final exists = await _secretStore.exists(account.id);
      switch (account.storageStatus) {
        case MfaStorageStatus.pending:
          pending.add(account.id);
          if (exists) {
            await _accountDao.updateStorageStatus(
              account.id,
              MfaStorageStatus.active,
            );
            promoted.add(account.id);
          } else {
            failed.add(account.id);
          }
        case MfaStorageStatus.deleting:
          try {
            await _secretStore.delete(account.id);
            await _relationDao.deleteByAccount(account.id);
            await _accountDao.delete(account.id);
            removed.add(account.id);
          } on Object {
            failed.add(account.id);
          }
        case MfaStorageStatus.active:
        case MfaStorageStatus.error:
        case MfaStorageStatus.missing:
          if (!exists) {
            await _accountDao.updateStorageStatus(
              account.id,
              MfaStorageStatus.missing,
            );
            missing.add(account.id);
          } else if (account.storageStatus == MfaStorageStatus.missing) {
            await _accountDao.updateStorageStatus(
              account.id,
              MfaStorageStatus.active,
            );
            promoted.add(account.id);
          }
      }
    }

    if (missing.isNotEmpty || failed.isNotEmpty) {
      LoggerUtils.w('MFA 自检：密钥缺失 ${missing.length} 个，异常 ${failed.length} 个');
    }
    return MfaRepairReport(
      markedMissing: missing,
      promoted: promoted,
      removed: removed,
      failed: failed,
    );
  }

  /// 关联资产（仅保存内部 ID）。
  Future<void> linkAsset({
    required MfaAccount account,
    required String assetId,
    String? description,
  }) async {
    await _relationDao.upsert(
      assetId: assetId,
      mfaAccountId: account.id,
      description: description,
    );
  }

  Future<void> unlinkAsset({
    required MfaAccount account,
    required String assetId,
  }) async {
    await _relationDao.deleteRelation(
      assetId: assetId,
      mfaAccountId: account.id,
    );
  }

  Future<List<String>> assetIdsOf(MfaAccount account) async {
    final relations = await _relationDao.listByAccount(account.id);
    return relations.map((item) => item.assetId).toList(growable: false);
  }

  String _validateSecret(String secret) {
    final normalized = secret.replaceAll(RegExp(r'[\s\-=]'), '').toUpperCase();
    if (normalized.isEmpty) {
      throw const AppException(AppErrorType.validation, '密钥不能为空');
    }
    if (!Base32.isValid(normalized)) {
      throw const AppException(
        AppErrorType.validation,
        '密钥不是合法的 Base32 字符串，请检查是否复制完整',
      );
    }
    if (Base32.decode(normalized).length < 10) {
      throw const AppException(
        AppErrorType.validation,
        '密钥长度过短，常见的 TOTP 密钥至少 16 个字符',
      );
    }
    return normalized;
  }

  String _validateAccountName(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '账号名称不能为空');
    }
    if (trimmed.length > maxAccountNameLength) {
      throw const AppException(
        AppErrorType.validation,
        '账号名称不能超过 $maxAccountNameLength 个字符',
      );
    }
    return trimmed;
  }

  void _validateOtpParams(int digits, int periodSeconds) {
    if (digits != 6 && digits != 8) {
      throw const AppException(AppErrorType.validation, '验证码位数只支持 6 位或 8 位');
    }
    if (periodSeconds < AppConstants.mfaMinPeriodSeconds ||
        periodSeconds > AppConstants.mfaMaxPeriodSeconds) {
      throw const AppException(
        AppErrorType.validation,
        '验证码周期需在 ${AppConstants.mfaMinPeriodSeconds} ~ '
        '${AppConstants.mfaMaxPeriodSeconds} 秒之间',
      );
    }
  }

  String _resolveDisplayName(
    String? custom,
    String issuer,
    String accountName,
  ) {
    final value = custom?.trim() ?? '';
    if (value.isNotEmpty) return value;
    final service = issuer.trim();
    if (service.isEmpty) return accountName;
    return '$service · $accountName';
  }

  /// 供 UI 判断是否已解锁。
  bool get isUnlocked => _lockService.isUnlocked;
}
