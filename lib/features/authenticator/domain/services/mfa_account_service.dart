import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/localization/app_error_messages.dart';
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
    this.recovered = const <String>[],
    this.removed = const <String>[],
    this.failed = const <String>[],
    this.needsRepair = const <String>[],
  });

  /// 元数据存在但密钥缺失的账号 ID。
  final List<String> markedMissing;

  /// pending 状态补完成为 active 的账号 ID。
  final List<String> promoted;

  /// 轮换引用丢失、回退到历史密钥后恢复可用的账号 ID。
  ///
  /// 只有能确认**旧密钥与旧算法参数成套匹配**时才会出现在这里（R11）。
  final List<String> recovered;

  /// 完成删除清理的账号 ID。
  final List<String> removed;

  /// 修复失败的账号 ID。
  final List<String> failed;

  /// 仍存在可用密钥、但无法确认与当前算法参数是否匹配的账号 ID。
  ///
  /// 这类账号被标记为 `error` 等待用户重新录入，**不删除**已有密钥，
  /// 因为旧密钥可能仍然有效，删掉就彻底没救了。
  final List<String> needsRepair;

  bool get hasIssues =>
      markedMissing.isNotEmpty ||
      promoted.isNotEmpty ||
      recovered.isNotEmpty ||
      removed.isNotEmpty ||
      failed.isNotEmpty ||
      needsRepair.isNotEmpty;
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

  /// 正在执行密钥替换的账号 ID（进程内，按账号互斥）。
  ///
  /// 为什么不用全局锁：不同账号的替换彼此无关，串行化只会让用户
  /// 在批量更换密钥时莫名排队（F05-3）。
  final Set<String> _replacingAccountIds = <String>{};

  Future<List<MfaAccount>> all() => _accountDao.listAll();

  Future<List<MfaAccount>> byCategory(String categoryId) =>
      _accountDao.listByCategory(categoryId);

  Future<List<MfaAccount>> byAsset(String assetId) =>
      _accountDao.listByAsset(assetId);

  Future<List<MfaAccount>> search(String keyword) =>
      _accountDao.search(keyword);

  Future<MfaAccount?> findById(String id) => _accountDao.findById(id);

  Future<int> count() => _accountDao.countAll();

  /// 校验草稿参数但不写库。
  ///
  /// 备份恢复前先做统一预校验，避免部分账号因密钥格式错误产生
  /// 「元数据已写入、密钥不可用」的中间态。
  void validateDraft(MfaAccountDraft draft) {
    _validateSecret(draft.secret);
    _validateAccountName(draft.accountName);
    _validateOtpParams(draft.digits, draft.periodSeconds);
  }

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
      // 两步都允许失败（例如安全存储不可用），但必须都尝试，
      // 否则会留下「有元数据没有密钥」的孤立账号。
      await _safeDelete(MfaSecretStore.keyOf(id));
      try {
        await _accountDao.delete(id);
      } on Object catch (cleanupError) {
        LoggerUtils.w('回滚 MFA 元数据失败：$cleanupError');
      }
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
  ///
  /// V3.3.1 起改为**分阶段可恢复**替换，避免「新密钥写入成功但元数据更新失败」
  /// 造成新密钥配旧算法参数（验证码永久错误）：
  ///
  /// 1. 校验解锁会话、新密钥格式与 OTP 参数；
  /// 2. 用新密钥试算一次验证码，确认参数自洽；
  /// 3. 写入临时引用 `.pending` 并校验可读；
  /// 4. 转正到轮换引用 `.r{时间戳}.{operationId}` 并校验可读；
  /// 5. 单次更新元数据（`secret_ref` 与算法参数同时生效）；
  /// 6. 成功后清理临时引用与旧引用；清理失败只记录，由启动自检兜底；
  /// 7. 任何一步失败都删除新引用，旧密钥与旧参数保持可用。
  ///
  /// V3.4.2（F05）加固：
  /// - **以账号为单位**互斥：同一账号不允许两次替换并行，不同账号互不阻塞；
  /// - 每次替换生成唯一 `operationId` 与唯一密钥引用；
  /// - 写入与提交阶段都校验解锁会话与 `sessionGeneration`；
  /// - 提交前重新读取账号，校验 `secretRef` / `updatedAt`，
  ///   防止过期对象覆盖别人刚完成的修改。
  Future<MfaAccount> replaceSecret({
    required MfaAccount account,
    required String secret,
    required MfaAlgorithm algorithm,
    required int digits,
    required int periodSeconds,
  }) async {
    if (!_lockService.ensureUnlocked()) {
      throw const AppException(
        AppErrorType.unauthorized,
        '验证器已锁定，请先验证身份',
        code: AppErrorMessages.mfaLocked,
      );
    }
    // 同一账号的替换必须串行：并行的两套临时引用会互相覆盖，
    // 最终无法判断哪个密钥对应哪套参数（F05-1/2）。
    if (!_replacingAccountIds.add(account.id)) {
      throw const AppException(
        AppErrorType.validation,
        '该账号正在更换密钥，请稍后重试',
        code: AppErrorMessages.mfaReplaceInProgress,
      );
    }
    final sessionGeneration = _lockService.sessionGeneration;
    try {
      final normalizedSecret = _validateSecret(secret);
      _validateOtpParams(digits, periodSeconds);
      final operationId = IdUtils.next();

      // 参数与新密钥必须能算出一个合法验证码，否则不允许写入。
      try {
        _totpService.generateWindow(
          secret: normalizedSecret,
          algorithm: algorithm,
          digits: digits,
          periodSeconds: periodSeconds,
        );
      } on AppException {
        rethrow;
      } on Object catch (error) {
        LoggerUtils.w('新密钥试算失败：$error');
        throw const AppException(AppErrorType.validation, '新密钥与所选参数不匹配，请检查后重试');
      }

      final previousRef = MfaSecretStore.resolveRef(
        account.id,
        account.secretRef,
      );
      final pendingRef = MfaSecretStore.pendingKeyOf(account.id);
      final rotatedRef = MfaSecretStore.rotatedKeyOf(
        account.id,
        DateTime.now(),
        operationId: operationId,
      );

      // 跨进程残留保护：上一次轮换异常退出时可能留下临时引用。
      // 这不能替代上面的互斥，但能挡住「崩溃后立刻重试」的场景。
      if (await _secretStore.existsRef(pendingRef)) {
        throw const AppException(
          AppErrorType.validation,
          '上一次更换密钥尚未完成，请稍后重试',
          code: AppErrorMessages.mfaReplaceInProgress,
        );
      }

      // 轮换日志：记录「上一个引用 + 与之匹配的参数」。
      // 若中途异常退出或轮换引用丢失，启动自检可据此**成套**恢复，
      // 而不是把旧密钥配上新参数（R11）。日志不含密钥内容。
      await _secretStore.writeRotationJournal(account.id, <String, Object?>{
        'operation_id': operationId,
        'previous_ref': previousRef,
        'algorithm': account.algorithm.wire,
        'digits': account.digits,
        'period_seconds': account.periodSeconds,
        'rotated_at': DateTime.now().millisecondsSinceEpoch,
        'target_ref': rotatedRef,
      });

      // 阶段 1：写临时引用。
      try {
        await _secretStore.writeRef(pendingRef, normalizedSecret);
        if (!await _secretStore.existsRef(pendingRef)) {
          throw const AppException(AppErrorType.unknown, '临时密钥写入后校验失败');
        }
      } on Object catch (error) {
        await _safeDelete(pendingRef);
        await _secretStore.deleteRotationJournal(account.id);
        LoggerUtils.w('更换 MFA 密钥失败（临时引用阶段）：$error');
        if (error is AppException) rethrow;
        throw const AppException(
          AppErrorType.unknown,
          '保存新密钥失败，原密钥保持不变，请检查系统安全存储后重试',
          code: AppErrorMessages.mfaSecretReplaceFailed,
        );
      }

      // 阶段 2：转正为正式轮换引用。
      try {
        await _secretStore.writeRef(rotatedRef, normalizedSecret);
        if (!await _secretStore.existsRef(rotatedRef)) {
          throw const AppException(AppErrorType.unknown, '新密钥写入后校验失败');
        }
      } on Object catch (error) {
        await _safeDelete(rotatedRef);
        await _safeDelete(pendingRef);
        await _secretStore.deleteRotationJournal(account.id);
        LoggerUtils.w('更换 MFA 密钥失败（正式引用阶段）：$error');
        if (error is AppException) rethrow;
        throw const AppException(
          AppErrorType.unknown,
          '保存新密钥失败，原密钥保持不变，请检查系统安全存储后重试',
          code: AppErrorMessages.mfaSecretReplaceFailed,
        );
      }

      // 阶段 2.5：提交前重新确认会话仍然有效，并重新读取账号。
      //
      // 从这里到元数据提交之间不能再信任调用方传入的 [account]：
      // 期间可能被锁定、账号被删除，或另一个入口（分类/备注编辑）
      // 已经改过这一行。用过期对象写回会把它人的修改覆盖掉（F05-8/9）。
      await _ensureSessionCurrent(sessionGeneration, rotatedRef, pendingRef);
      final current = await _accountDao.findById(account.id);
      if (current == null) {
        await _rollbackReplacement(rotatedRef, pendingRef, account.id);
        throw const AppException(
          AppErrorType.validation,
          '账号已被删除，无法更换密钥',
          code: AppErrorMessages.mfaAccountDeleted,
        );
      }
      final currentRef = MfaSecretStore.resolveRef(
        current.id,
        current.secretRef,
      );
      final stale =
          currentRef != previousRef ||
          current.updatedAt.isAfter(account.updatedAt) ||
          current.storageStatus == MfaStorageStatus.deleting;
      if (stale) {
        await _rollbackReplacement(rotatedRef, pendingRef, account.id);
        throw const AppException(
          AppErrorType.validation,
          '账号信息已被其他操作修改，请刷新后重试',
          code: AppErrorMessages.mfaReplaceStale,
        );
      }

      // 阶段 3：元数据提交（引用与算法参数在同一行更新，天然原子）。
      final updated = current.copyWith(
        secretRef: rotatedRef,
        algorithm: algorithm,
        digits: digits,
        periodSeconds: periodSeconds,
        storageStatus: MfaStorageStatus.active,
        updatedAt: DateTime.now(),
      );
      try {
        await _accountDao.update(updated);
      } on Object catch (error) {
        await _rollbackReplacement(rotatedRef, pendingRef, account.id);
        LoggerUtils.w('更换 MFA 密钥失败（元数据阶段）：$error');
        throw const AppException(
          AppErrorType.unknown,
          '更新账号参数失败，原密钥与旧参数仍然可用，请重试',
          code: AppErrorMessages.mfaParamCommitFailed,
        );
      }

      // 阶段 4：清理旧密钥。失败不影响一致性，启动自检会重试。
      await _safeDelete(pendingRef);
      if (previousRef == rotatedRef) {
        // 极端情况：同一毫秒内重复轮换，旧引用即新引用，不能删除。
        return updated;
      }
      await _safeDelete(previousRef);
      // 轮换日志**保留**：它描述的是「上一代密钥 + 配套参数」，
      // 正是旧密钥在安全存储恢复不完整时重新出现后，能够成套恢复的唯一依据。
      // 日志里只有引用与参数、没有密钥，保留成本可以忽略。
      return updated;
    } finally {
      _replacingAccountIds.remove(account.id);
    }
  }

  /// 校验解锁会话在异步阶段之间没有被作废。
  ///
  /// 被锁定/重新验证后继续提交，会让「用户已经离开」的流程仍然写密钥，
  /// 因此这里先补偿清理新引用再抛错（F05-6/7）。
  Future<void> _ensureSessionCurrent(
    int generation,
    String rotatedRef,
    String pendingRef,
  ) async {
    if (_lockService.isUnlocked &&
        generation == _lockService.sessionGeneration) {
      return;
    }
    await _rollbackReplacement(rotatedRef, pendingRef, null);
    throw const AppException(
      AppErrorType.unauthorized,
      '验证器已锁定，请先验证身份',
      code: AppErrorMessages.mfaLocked,
    );
  }

  /// 替换失败后的补偿：删除本次写入的新引用，旧密钥与旧参数保持可用。
  ///
  /// 轮换日志在失败路径上删除：它记录的是「上一代」信息，
  /// 本次没有产生新的一代，保留会让自检误判。
  Future<void> _rollbackReplacement(
    String rotatedRef,
    String pendingRef,
    String? accountId,
  ) async {
    await _safeDelete(rotatedRef);
    await _safeDelete(pendingRef);
    if (accountId != null) {
      await _secretStore.deleteRotationJournal(accountId);
    }
  }

  /// 删除账号：先标记 deleting，再清理密钥与关联关系。
  Future<void> delete(MfaAccount account) async {
    await _accountDao.updateStorageStatus(
      account.id,
      MfaStorageStatus.deleting,
    );
    try {
      final ref = MfaSecretStore.resolveRef(account.id, account.secretRef);
      await _secretStore.deleteRef(ref);
      // 轮换残留与未提交的临时引用一并清理。
      await _safeDelete(MfaSecretStore.pendingKeyOf(account.id));
      final legacyRef = MfaSecretStore.legacyKeyOf(account.id);
      if (ref != legacyRef) {
        await _safeDelete(legacyRef);
      }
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
    final secret = await _secretStore.readRef(
      MfaSecretStore.resolveRef(account.id, account.secretRef),
    );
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
        final stored = await _secretStore.readRef(
          MfaSecretStore.resolveRef(account.id, account.secretRef),
        );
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
  ///
  /// 恢复动作：
  /// - 清理未提交的 `.pending` 临时密钥（更换密钥中途异常退出）；
  /// - 轮换引用丢失但旧引用仍存在时回退，**并且同步恢复匹配的算法参数**
  ///   （R11：旧密钥 + 新参数会生成永久错误的验证码）；
  /// - 无法确认旧密钥对应哪套参数时标记 `error` 等待用户修复，
  ///   不猜测、也不删除旧密钥；
  /// - 清理已切换到轮换引用后残留的历史键（旧密钥清理失败的重试）。
  Future<MfaRepairReport> repairOnStartup() async {
    final pending = <String>[];
    final promoted = <String>[];
    final recovered = <String>[];
    final removed = <String>[];
    final failed = <String>[];
    final missing = <String>[];
    final needsRepair = <String>[];

    final accounts = await _accountDao.listAll();
    for (final account in accounts) {
      final legacyRef = MfaSecretStore.legacyKeyOf(account.id);
      var ref = MfaSecretStore.resolveRef(account.id, account.secretRef);

      // 未提交的临时密钥一律丢弃：提交永远先改元数据，见 replaceSecret。
      await _safeDelete(MfaSecretStore.pendingKeyOf(account.id));

      var exists = await _secretStore.existsRef(ref);
      if (!exists) {
        // 轮换引用丢失（如安全存储恢复不完整）：尝试成套回退。
        final journal = await _secretStore.readRotationJournal(account.id);
        final journalRef = journal?['previous_ref'] as String?;

        String? candidateRef;
        if (journalRef != null &&
            journalRef != ref &&
            await _secretStore.existsRef(journalRef)) {
          candidateRef = journalRef;
        } else if (ref != legacyRef &&
            await _secretStore.existsRef(legacyRef)) {
          candidateRef = legacyRef;
        }

        if (candidateRef != null) {
          // 只有「回退目标 == 日志记录的上一引用」**且参数成套齐全**时，
          // 才知道它配哪套参数（F05-11/12）。
          // 缺一项就说明无法验证一致性：宁可标记待修复，也不能猜。
          final journalAlgorithm = _journalAlgorithm(journal?['algorithm']);
          final journalDigits = (journal?['digits'] as num?)?.toInt();
          final journalPeriod = (journal?['period_seconds'] as num?)?.toInt();
          final journalComplete =
              journal != null &&
              journalRef == candidateRef &&
              journalAlgorithm != null &&
              (journalDigits == 6 || journalDigits == 8) &&
              journalPeriod != null &&
              journalPeriod >= AppConstants.mfaMinPeriodSeconds &&
              journalPeriod <= AppConstants.mfaMaxPeriodSeconds;
          if (journalComplete) {
            final restored = account.copyWith(
              secretRef: candidateRef,
              algorithm: journalAlgorithm,
              digits: journalDigits,
              periodSeconds: journalPeriod,
              storageStatus: MfaStorageStatus.active,
              updatedAt: DateTime.now(),
            );
            await _accountDao.update(restored);
            ref = candidateRef;
            exists = true;
            recovered.add(account.id);
            // 日志保留：重复执行自检时仍能判断一致性，保持幂等。
          } else {
            // 有可用密钥，但无法证明它匹配当前算法参数：
            // 标记为需要修复，绝不标记 active 生成错误验证码，
            // 也不删除密钥（用户重新录入前它仍是唯一的恢复来源）。
            await _accountDao.updateStorageStatus(
              account.id,
              MfaStorageStatus.error,
            );
            needsRepair.add(account.id);
            LoggerUtils.w('MFA 自检：账号 ${account.id} 密钥与参数无法确认匹配，已标记待修复');
            // 跳过后续清理：历史键现在是唯一可用的密钥，不能删。
            continue;
          }
        }
      }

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
            await _secretStore.deleteRef(ref);
            await _safeDelete(MfaSecretStore.pendingKeyOf(account.id));
            if (ref != legacyRef) await _safeDelete(legacyRef);
            await _secretStore.deleteRotationJournal(account.id);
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

      // 已使用轮换引用且可用时，历史键属于旧密钥残留。
      if (exists && ref != legacyRef) {
        await _safeDelete(legacyRef);
      }
    }

    if (missing.isNotEmpty ||
        failed.isNotEmpty ||
        recovered.isNotEmpty ||
        needsRepair.isNotEmpty) {
      LoggerUtils.w(
        'MFA 自检：密钥缺失 ${missing.length} 个，异常 ${failed.length} 个，'
        '成套回退恢复 ${recovered.length} 个，待修复 ${needsRepair.length} 个',
      );
    }
    return MfaRepairReport(
      markedMissing: missing,
      promoted: promoted,
      recovered: recovered,
      removed: removed,
      failed: failed,
      needsRepair: needsRepair,
    );
  }

  /// 轮换日志里的算法名必须与枚举 wire 完全一致。
  ///
  /// [MfaAlgorithm.fromWire] 对未知值会回退 sha1——那等于「猜参数」，
  /// 恢复旧密钥后验证码会永久错误。这里宁可返回 `null` 让自检标记待修复。
  static MfaAlgorithm? _journalAlgorithm(Object? wire) {
    if (wire is! String || wire.isEmpty) return null;
    final normalized = wire.toUpperCase();
    for (final algorithm in MfaAlgorithm.values) {
      if (algorithm.wire == normalized) return algorithm;
    }
    return null;
  }

  /// 清理安全存储引用；返回是否确实清理成功（供调用方决定后续动作）。
  Future<bool> _safeDelete(String secretRef) async {
    try {
      await _secretStore.deleteRef(secretRef);
      return true;
    } on Object {
      LoggerUtils.w('清理 MFA 密钥引用失败');
      return false;
    }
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
