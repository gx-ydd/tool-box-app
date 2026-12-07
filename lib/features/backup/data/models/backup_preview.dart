/// 备份文件预览信息。
class BackupPreview {
  const BackupPreview({
    required this.formatVersion,
    required this.appVersion,
    required this.createdAt,
    required this.itemCount,
    required this.fileSizeBytes,
    required this.sha256,
  });

  final int formatVersion;
  final String appVersion;
  final DateTime createdAt;
  final Map<String, int> itemCount;
  final int fileSizeBytes;
  final String sha256;

  int get totalItems => itemCount.values.fold(0, (sum, value) => sum + value);
}
