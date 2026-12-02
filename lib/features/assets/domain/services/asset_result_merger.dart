import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../data/models/asset_draft.dart';
import 'asset_evidence_validator.dart';
import 'asset_field_extractor.dart';
import 'asset_local_parser.dart';

/// 单条 AI 解析结果的校验报告。
class AssetMergeItem {
  AssetMergeItem({
    required this.draft,
    required this.batchId,
    required this.sourceRowId,
    required this.status,
    this.reason,
  });

  final AssetDraft draft;
  final String batchId;

  /// 该资产来自的来源行编号。
  final String? sourceRowId;

  /// 合并状态。
  final AssetMergeStatus status;

  /// 状态原因（缺失/虚构/冲突等）。
  final String? reason;
}

/// 合并状态。
enum AssetMergeStatus {
  /// 正常合并。
  merged,

  /// AI 返回了输入中不存在的资产行（虚构）。
  fabricated,

  /// 字段与本地解析结果冲突。
  conflicted,

  /// 字段未通过本地证据校验。
  evidenceFailed,
}

/// 批次合并的整体报告。
class MergeReport {
  const MergeReport({
    required this.drafts,
    required this.fabricatedRowIds,
    required this.conflictedRowIds,
    required this.missingRowIds,
    required this.duplicateGroups,
    required this.warnings,
  });

  /// 合并后的资产草稿（按原始 row_id 顺序）。
  final List<AssetDraft> drafts;

  /// AI 编造的来源行编号（输入中不存在）。
  final List<String> fabricatedRowIds;

  /// 与本地解析冲突的来源行编号。
  final List<String> conflictedRowIds;

  /// 输入中存在但 AI 漏掉的来源行编号。
  final List<String> missingRowIds;

  /// 重复资产分组（每组内 row_id 互为重复）。
  final List<List<String>> duplicateGroups;

  /// 合并过程中的全局警告。
  final List<String> warnings;

  bool get hasIssues =>
      fabricatedRowIds.isNotEmpty ||
      conflictedRowIds.isNotEmpty ||
      missingRowIds.isNotEmpty;
}

/// 本地结果合并器。
///
/// 所有批次 AI 分析结果在 Flutter 本地完成：
/// - JSON 解析与数据结构校验；
/// - 字段格式校验（实例 ID/IP/日期格式）；
/// - 字段来源校验（实例 ID/IP/到期时间必须出现在 OCR 原文中）；
/// - 资产结果合并；
/// - 重复资产检测（按 identity_key：provider|account|region|externalId）；
/// - 冲突字段检测（与本地解析结果对比）；
/// - 原始顺序恢复（按 row_id 排序）；
/// - 缺失资产检查（输入的候选行是否都有对应结果）；
/// - 虚构资产检查（AI 是否编造了输入中不存在的 row_id）。
///
/// 禁止将全部批次结果再次发送给 AI 进行汇总。
class AssetResultMerger {
  const AssetResultMerger({
    this.evidenceValidator = const AssetEvidenceValidator(),
    this.fieldExtractor = const AssetFieldExtractor(),
  });

  final AssetEvidenceValidator evidenceValidator;
  final AssetFieldExtractor fieldExtractor;

  /// 合并本地解析结果与各批次 AI 结果。
  ///
  /// [localOutcome] 本地高置信度解析的资产；
  /// [aiItems] 各批次 AI 返回的草稿（已解析为 [AssetDraft]）；
  /// [expectedRowIds] 输入 TSV 中所有候选行的 row_id（用于缺失检查）；
  /// [ocrText] 原始 OCR 文本（用于证据校验）；
  /// [hints] 本地提取的字段线索（用于证据校验）。
  MergeReport merge({
    required LocalParseOutcome localOutcome,
    required List<AssetDraft> aiItems,
    required List<String> expectedRowIds,
    required String ocrText,
    AssetRuleHints? hints,
  }) {
    final byRowId = <String, AssetDraft>{};
    final fabricated = <String>[];
    final conflicted = <String>[];
    final warnings = <String>[];

    // 1. 先放入本地解析结果。
    for (final local in localOutcome.assets) {
      for (final rowId in local.sourceRowIds) {
        byRowId[rowId] = local.draft;
      }
    }

    // 2. 合并 AI 结果。
    for (final ai in aiItems) {
      final rowId = _extractRowId(ai);
      if (rowId == null) {
        // AI 没有返回 source_row_id，按 identity_key 去重后保留。
        final key = _identityKey(ai);
        final existing = byRowId.values.firstWhere(
          (item) => _identityKey(item) == key && key.isNotEmpty,
          orElse: () => ai,
        );
        if (existing != ai) {
          conflicted.add('unknown');
          warnings.add('AI 返回了未携带来源行编号的资产，已按去重保留');
        }
        continue;
      }

      if (!expectedRowIds.contains(rowId)) {
        fabricated.add(rowId);
        warnings.add('AI 返回了输入中不存在的来源行 $rowId，已标记为虚构并丢弃');
        continue;
      }

      final localDraft = byRowId[rowId];
      if (localDraft != null) {
        // 与本地解析冲突检测：实例 ID/IP 不一致视为冲突，保留 AI 结果但标记。
        if (_hasConflict(localDraft, ai)) {
          conflicted.add(rowId);
          warnings.add('来源行 $rowId 的 AI 结果与本地解析冲突，请人工复核');
        }
      }

      // 证据校验：实例 ID/IP/到期时间必须出现在 OCR 原文中。
      final verified = evidenceValidator.verify(
        ai,
        ocrText: ocrText,
        hints: hints,
      );
      byRowId[rowId] = verified;
    }

    // 3. 缺失检查：输入的候选行是否都有对应结果。
    final missing = <String>[];
    for (final rowId in expectedRowIds) {
      if (!byRowId.containsKey(rowId)) {
        missing.add(rowId);
      }
    }
    if (missing.isNotEmpty) {
      warnings.add(
        '以下来源行未被识别：${missing.take(5).join(', ')}'
        '${missing.length > 5 ? ' 等 ${missing.length} 行' : ''}，可单独重新分析',
      );
    }

    // 4. 重复资产检测（按 identity_key）。
    final duplicateGroups = _detectDuplicates(byRowId.values.toList());

    // 5. 按原始 row_id 顺序恢复。
    final ordered = <AssetDraft>[];
    for (final rowId in expectedRowIds) {
      final draft = byRowId[rowId];
      if (draft != null) ordered.add(draft);
    }
    // 加入未携带 row_id 的 AI 结果（已在去重时处理）。
    for (final draft in byRowId.values) {
      if (!ordered.contains(draft)) ordered.add(draft);
    }

    if (ordered.length > AppConstants.maxAssetsPerImport) {
      throw AppException(
        AppErrorType.validation,
        '单次识别资产数量超过 ${AppConstants.maxAssetsPerImport} 条，请分次识别',
      );
    }

    if (ordered.isEmpty) {
      throw const AppException(
        AppErrorType.server,
        'AI 未能从识别文本中提取到资产信息，请确认截图包含资产列表后重试',
      );
    }

    return MergeReport(
      drafts: ordered,
      fabricatedRowIds: fabricated,
      conflictedRowIds: conflicted,
      missingRowIds: missing,
      duplicateGroups: duplicateGroups,
      warnings: warnings,
    );
  }

  /// 从草稿中提取来源行编号。
  ///
  /// 兼容 AI 返回的 `source_row_id`（单值）与历史 `source_rows`（列表）。
  String? _extractRowId(AssetDraft draft) {
    if (draft.sourceRows.isEmpty) return null;
    final first = draft.sourceRows.first;
    // 归一化：ROW_1 / R1 / 1 都视为 R1。
    return _normalizeRowId(first);
  }

  String? _normalizeRowId(String raw) {
    final match = RegExp(r'R(\d+)').firstMatch(raw);
    if (match != null) return 'R${match.group(1)}';
    final match2 = RegExp(r'ROW_(\d+)').firstMatch(raw);
    if (match2 != null) return 'R${match2.group(1)}';
    final match3 = RegExp(r'^(\d+)$').firstMatch(raw);
    if (match3 != null) return 'R${match3.group(1)}';
    return raw;
  }

  /// 资产 identity_key：provider|accountKey|region|externalId。
  ///
  /// 仅用于重复检测，**不**仅凭名称或 IP 自动合并（项目约定）。
  String _identityKey(AssetDraft draft) {
    if (draft.externalId == null || draft.externalId!.isEmpty) return '';
    return <String>[
      draft.provider ?? '',
      draft.accountKey,
      draft.region ?? '',
      draft.externalId!,
    ].join('|');
  }

  bool _hasConflict(AssetDraft local, AssetDraft ai) {
    if (local.externalId != null &&
        ai.externalId != null &&
        local.externalId != ai.externalId) {
      return true;
    }
    if (local.publicIp != null &&
        ai.publicIp != null &&
        local.publicIp != ai.publicIp) {
      return true;
    }
    if (local.privateIp != null &&
        ai.privateIp != null &&
        local.privateIp != ai.privateIp) {
      return true;
    }
    return false;
  }

  List<List<String>> _detectDuplicates(List<AssetDraft> drafts) {
    final groups = <String, List<String>>{};
    for (final draft in drafts) {
      final key = _identityKey(draft);
      if (key.isEmpty) continue;
      groups.putIfAbsent(key, () => <String>[]).addAll(draft.sourceRows);
    }
    return groups.values
        .where((rowIds) => rowIds.length > 1)
        .map((rowIds) => rowIds.toSet().toList())
        .toList(growable: false);
  }
}
