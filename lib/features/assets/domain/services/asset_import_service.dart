import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/models/asset.dart';
import '../../data/models/asset_draft.dart';
import '../../data/models/asset_import_batch.dart';
import '../../data/repositories/asset_repository.dart';

/// 单条资产的导入结果。
enum AssetImportStatus {
  created('新增'),
  updated('更新'),
  unchanged('无变化'),
  duplicateSkipped('疑似重复，已跳过'),
  invalid('信息不完整');

  const AssetImportStatus(this.label);

  final String label;
}

class AssetImportItemResult {
  const AssetImportItemResult({
    required this.name,
    required this.status,
    this.assetId,
    this.message,
  });

  final String name;
  final AssetImportStatus status;
  final String? assetId;
  final String? message;
}

/// 导入汇总。
class AssetImportSummary {
  const AssetImportSummary({required this.batchId, required this.items});

  final String batchId;
  final List<AssetImportItemResult> items;

  int get created => _count(AssetImportStatus.created);
  int get updated => _count(AssetImportStatus.updated);
  int get unchanged => _count(AssetImportStatus.unchanged);
  int get skipped => _count(AssetImportStatus.duplicateSkipped);
  int get invalid => _count(AssetImportStatus.invalid);

  int get imported => created + updated;

  bool get hasChanges => imported > 0;

  int _count(AssetImportStatus status) =>
      items.where((item) => item.status == status).length;

  /// 需要提示给用户的信息（跳过、无效、更新）。
  List<String> get notices => items
      .where((item) => item.message != null)
      .map((item) => '${item.name}：${item.message}')
      .toList(growable: false);
}

/// 资产导入服务。
///
/// 职责：
/// - 记录识别批次（来源、行数、识别条数）；
/// - 逐条判定「新增 / 更新 / 无变化 / 疑似重复」；
/// - 在同一事务中写入正式资产，保证部分失败不会留下半成品。
///
/// 去重规则：**只有存在外部实例 ID 时才按身份键合并**；
/// 仅名称或 IP 相同只会提示重复，绝不自动合并（由用户勾选确认）。
class AssetImportService {
  AssetImportService({
    required AppDatabase database,
    required AssetRepository repository,
    DateTime Function()? clock,
  }) : _database = database,
       _repository = repository,
       _clock = clock ?? DateTime.now;

  final AppDatabase _database;
  final AssetRepository _repository;
  final DateTime Function() _clock;

  /// 创建识别批次，返回批次 ID。
  Future<String> createBatch({
    required String source,
    required String ocrEngine,
    required int tokenCount,
    required int rowCount,
    required int assetCount,
    List<String> warnings = const <String>[],
  }) async {
    final now = _clock();
    final batch = AssetImportBatch(
      id: IdUtils.next(),
      source: source,
      ocrEngine: ocrEngine,
      tokenCount: tokenCount,
      rowCount: rowCount,
      assetCount: assetCount,
      status: AssetImportBatch.statusDraft,
      warnings: warnings,
      createdAt: now,
      updatedAt: now,
    );
    await _repository.createBatch(batch);
    return batch.id;
  }

  Future<void> cancelBatch(String batchId) {
    return _repository.finishBatch(
      batchId,
      status: AssetImportBatch.statusCancelled,
      importedCount: 0,
    );
  }

  /// 导入用户勾选的资产草稿。
  ///
  /// 查询（去重判断）在事务外完成，事务内只做写入，
  /// 避免在 sqflite 事务中再通过 `db` 发起查询造成排队阻塞。
  Future<AssetImportSummary> importDrafts(
    List<AssetDraft> drafts, {
    required String batchId,
    bool allowCreateForPossibleDuplicates = false,
  }) async {
    final selected = drafts.where((draft) => draft.selected).toList();
    if (selected.length > AppConstants.maxAssetsPerImport) {
      throw StateError('单次导入资产数量超过上限');
    }

    final now = _clock();
    final plans = <_ImportPlan>[];
    for (final draft in selected) {
      plans.add(await _plan(draft, allowCreateForPossibleDuplicates));
    }

    final items = <AssetImportItemResult>[];
    await _database.db.transaction((txn) async {
      for (final plan in plans) {
        final result = await _execute(
          plan,
          batchId: batchId,
          now: now,
          txn: txn,
        );
        items.add(result);
      }
    });

    await _repository.finishBatch(
      batchId,
      status: AssetImportBatch.statusImported,
      importedCount: items
          .where(
            (item) =>
                item.status == AssetImportStatus.created ||
                item.status == AssetImportStatus.updated,
          )
          .length,
    );

    LoggerUtils.i(
      '资产导入完成：新增 ${items.where((e) => e.status == AssetImportStatus.created).length}、'
      '更新 ${items.where((e) => e.status == AssetImportStatus.updated).length}',
    );

    return AssetImportSummary(batchId: batchId, items: items);
  }

  Future<_ImportPlan> _plan(
    AssetDraft draft,
    bool allowCreateForPossibleDuplicates,
  ) async {
    final name = draft.name.trim();
    final identityKey = Asset.buildIdentityKey(
      provider: draft.provider,
      accountKey: draft.accountKey,
      region: draft.region,
      externalId: draft.externalId,
    );

    if (name.isEmpty) {
      return _ImportPlan(draft: draft, identityKey: identityKey);
    }

    final existing = identityKey == null
        ? null
        : await _repository.findByIdentityKey(identityKey);

    final duplicates =
        (identityKey == null && !allowCreateForPossibleDuplicates)
        ? await _repository.possibleDuplicates(
            name: name,
            publicIp: draft.publicIp,
          )
        : const <Asset>[];

    return _ImportPlan(
      draft: draft,
      identityKey: identityKey,
      existing: existing,
      duplicates: duplicates,
    );
  }

  Future<AssetImportItemResult> _execute(
    _ImportPlan plan, {
    required String batchId,
    required DateTime now,
    required Transaction txn,
  }) async {
    final draft = plan.draft;
    final name = draft.name.trim();

    if (name.isEmpty) {
      return AssetImportItemResult(
        name: draft.displayName,
        status: AssetImportStatus.invalid,
        message: '缺少资产名称，已跳过',
      );
    }

    final existing = plan.existing;
    if (existing != null) {
      if (_isSame(existing, draft)) {
        return AssetImportItemResult(
          name: name,
          status: AssetImportStatus.unchanged,
          assetId: existing.id,
          message: '与已有资产一致，未重复写入',
        );
      }
      final updated = _applyDraft(existing, draft, batchId: batchId, now: now);
      await txn.update(
        'assets',
        updated.toMap(),
        where: 'id = ?',
        whereArgs: <Object?>[updated.id],
      );
      return AssetImportItemResult(
        name: name,
        status: AssetImportStatus.updated,
        assetId: updated.id,
        message: '已更新到期时间等字段',
      );
    }

    if (plan.duplicates.isNotEmpty) {
      return AssetImportItemResult(
        name: name,
        status: AssetImportStatus.duplicateSkipped,
        assetId: plan.duplicates.first.id,
        message: '已存在同名同 IP 的资产「${plan.duplicates.first.name}」，未自动创建',
      );
    }

    final created = Asset(
      id: IdUtils.next(),
      name: name,
      assetType: draft.assetType,
      provider: draft.provider,
      accountKey: draft.accountKey,
      externalId: draft.externalId,
      region: draft.region,
      publicIp: draft.publicIp,
      privateIp: draft.privateIp,
      billingType: draft.billingType,
      expiresAt: draft.expiresAt?.toUtc(),
      advanceReminderDays: draft.advanceReminderDays > 0
          ? draft.advanceReminderDays
          : AppConstants.defaultAssetAdvanceDays,
      attributes: draft.attributes,
      identityKey: plan.identityKey,
      source: 'ocr',
      lastImportId: batchId,
      createdAt: now,
      updatedAt: now,
    );
    await txn.insert('assets', created.toMap());
    return AssetImportItemResult(
      name: name,
      status: AssetImportStatus.created,
      assetId: created.id,
    );
  }

  /// 把草稿字段覆盖到已有资产上。
  ///
  /// 识别结果为空的可选字段不覆盖旧值，避免一次不完整的截图抹掉已有信息。
  Asset _applyDraft(
    Asset existing,
    AssetDraft draft, {
    required String batchId,
    required DateTime now,
  }) {
    return existing.copyWith(
      name: draft.name.trim().isEmpty ? existing.name : draft.name.trim(),
      assetType: draft.assetType,
      provider: () => draft.provider ?? existing.provider,
      accountKey: draft.accountKey.trim().isEmpty
          ? existing.accountKey
          : draft.accountKey,
      region: () => draft.region ?? existing.region,
      publicIp: () => draft.publicIp ?? existing.publicIp,
      privateIp: () => draft.privateIp ?? existing.privateIp,
      billingType: () => draft.billingType ?? existing.billingType,
      expiresAt: () => draft.expiresAt?.toUtc() ?? existing.expiresAt,
      advanceReminderDays: draft.advanceReminderDays > 0
          ? draft.advanceReminderDays
          : existing.advanceReminderDays,
      attributes: <String, dynamic>{
        ...existing.attributes,
        ...draft.attributes,
      },
      identityKey: () => Asset.buildIdentityKey(
        provider: draft.provider ?? existing.provider,
        accountKey: draft.accountKey.isEmpty
            ? existing.accountKey
            : draft.accountKey,
        region: draft.region ?? existing.region,
        externalId: draft.externalId ?? existing.externalId,
      ),
      lastImportId: () => batchId,
      updatedAt: now,
    );
  }

  bool _isSame(Asset existing, AssetDraft draft) {
    if (existing.name != draft.name.trim()) return false;
    if (existing.assetType != draft.assetType) return false;
    if (existing.publicIp != draft.publicIp) return false;
    if (existing.privateIp != draft.privateIp) return false;
    if (existing.region != draft.region) return false;
    if (existing.billingType != draft.billingType) return false;

    final existingExpiry = existing.expiresAt;
    final draftExpiry = draft.expiresAt?.toUtc();
    if (existingExpiry == null && draftExpiry == null) return true;
    if (existingExpiry == null || draftExpiry == null) return false;
    return DateTimeUtils.toUtcMs(existingExpiry) ==
        DateTimeUtils.toUtcMs(draftExpiry);
  }
}

/// 导入计划：把「查」与「写」分开，事务内不再发起查询。
class _ImportPlan {
  const _ImportPlan({
    required this.draft,
    required this.identityKey,
    this.existing,
    this.duplicates = const <Asset>[],
  });

  final AssetDraft draft;
  final String? identityKey;
  final Asset? existing;
  final List<Asset> duplicates;
}
