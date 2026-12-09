import '../../../../core/localization/app_l10n.dart';

/// 恢复结果。
///
/// 语义（V3.3.1 / V3.4.2）：
/// - [imported] 实际新增成功的记录数（不含被跳过的重复记录）；
/// - [skipped] 因主键已存在而跳过的记录数；
/// - [failed] 整体恢复模式下为空：任何必要数据失败都会整体回滚并抛出异常；
/// - [conflictFiles] 目标位置已有内容不同的用户文件而被保留的附件数，
///   既不算成功也不算失败，必须让用户看到；
/// - [warnings] 数据已恢复但需要用户注意的项（附件/通知/FTS）。
///
/// 摘要按**当前语言**生成（与通知对账摘要一致）：结果会被持久化到记录表，
/// 因此语言切换后历史记录仍显示当时的语言，这是刻意取舍。
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.restoredFiles = 0,
    this.skippedFiles = 0,
    this.failedFiles = 0,
    this.conflictFiles = 0,
    this.warnings = const <String>[],
    this.status = 'success',
    this.notificationsSynced = true,
    this.ftsRebuilt = false,
    this.ftsFailed = false,
  });

  final Map<String, int> imported;
  final Map<String, int> skipped;
  final Map<String, int> failed;
  final int restoredFiles;
  final int skippedFiles;
  final int failedFiles;

  /// 目标已存在内容不同的用户文件，按合并语义保留原文件的附件数。
  final int conflictFiles;

  final List<String> warnings;

  /// `success` 或 `partial_success`。
  final String status;
  final bool notificationsSynced;
  final bool ftsRebuilt;

  /// 全文索引重建失败（仅在环境支持 FTS5 时才可能为 `true`）。
  ///
  /// 与 [ftsRebuilt] 配合区分三种情况：
  /// - 支持并成功：`ftsRebuilt = true`，`ftsFailed = false`；
  /// - 环境不支持：两者都为 `false`（不是故障）；
  /// - 支持但失败：`ftsRebuilt = false`，`ftsFailed = true` → 必须算部分成功。
  final bool ftsFailed;

  int get importedTotal => imported.values.fold(0, (sum, value) => sum + value);

  int get skippedTotal => skipped.values.fold(0, (sum, value) => sum + value);

  int get failedTotal => failed.values.fold(0, (sum, value) => sum + value);

  bool get isPartial => status == 'partial_success';

  /// 面向用户的一句话结果。
  ///
  /// 部分成功时必须说清楚「哪一项没完成」，不能笼统写成全部成功。
  String get summary {
    final strings = AppL10n.strings;
    final parts = <String>[strings.restoreSummaryImported(importedTotal)];
    if (skippedTotal > 0) {
      parts.add(strings.restoreSummarySkipped(skippedTotal));
    }
    if (restoredFiles > 0) {
      parts.add(strings.restoreSummaryFilesRestored(restoredFiles));
    }
    if (skippedFiles > 0) {
      parts.add(strings.restoreSummaryFilesSkipped(skippedFiles));
    }
    if (failedFiles > 0) {
      parts.add(strings.restoreSummaryFilesFailed(failedFiles));
    }
    if (conflictFiles > 0) {
      parts.add(strings.restoreSummaryFilesConflict(conflictFiles));
    }
    if (!notificationsSynced) {
      parts.add(strings.restoreSummaryNotificationsPending);
    }
    if (ftsFailed) {
      parts.add(strings.restoreSummaryFtsPending);
    }
    if (isPartial) {
      parts.add(strings.restoreSummaryPartial);
    }
    return parts.join(strings.commonListSeparator);
  }
}
