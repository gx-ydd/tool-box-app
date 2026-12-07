/// 恢复结果。
///
/// 语义（V3.3.1）：
/// - [imported] 实际新增成功的记录数（不含被跳过的重复记录）；
/// - [skipped] 因主键已存在而跳过的记录数；
/// - [failed] 整体恢复模式下为空：任何必要数据失败都会整体回滚并抛出异常；
/// - [warnings] 数据已恢复但需要用户注意的项（附件/通知/FTS）。
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.imported,
    required this.skipped,
    required this.failed,
    this.restoredFiles = 0,
    this.skippedFiles = 0,
    this.failedFiles = 0,
    this.warnings = const <String>[],
    this.status = 'success',
    this.notificationsSynced = true,
    this.ftsRebuilt = false,
  });

  final Map<String, int> imported;
  final Map<String, int> skipped;
  final Map<String, int> failed;
  final int restoredFiles;
  final int skippedFiles;
  final int failedFiles;
  final List<String> warnings;

  /// `success` 或 `partial_success`。
  final String status;
  final bool notificationsSynced;
  final bool ftsRebuilt;

  int get importedTotal => imported.values.fold(0, (sum, value) => sum + value);

  int get skippedTotal => skipped.values.fold(0, (sum, value) => sum + value);

  int get failedTotal => failed.values.fold(0, (sum, value) => sum + value);

  bool get isPartial => status == 'partial_success';

  String get summary {
    final buffer = StringBuffer('已合并 $importedTotal 条记录');
    if (skippedTotal > 0) buffer.write('，跳过已存在 $skippedTotal 条');
    if (restoredFiles > 0) buffer.write('，恢复附件 $restoredFiles 个');
    if (skippedFiles > 0) buffer.write('，附件已存在 $skippedFiles 个');
    if (failedFiles > 0) buffer.write('，附件失败 $failedFiles 个');
    if (isPartial) buffer.write('（部分成功，请查看提示）');
    return buffer.toString();
  }
}
