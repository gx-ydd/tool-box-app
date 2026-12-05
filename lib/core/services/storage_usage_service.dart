import 'dart:io';

import 'package:path/path.dart' as p;

import '../database/app_database.dart';
import '../utils/logger_utils.dart';
import 'file_storage_service.dart';
import 'temp_file_service.dart';

/// 应用存储占用快照（全部为**实际可统计**的字节数）。
class StorageUsage {
  const StorageUsage({
    this.databaseBytes = 0,
    this.ocrCacheBytes = 0,
    this.ocrCacheCount = 0,
    this.imageCacheBytes = 0,
    this.imageCacheCount = 0,
    this.knowledgeAttachmentBytes = 0,
    this.backupBytes = 0,
    this.mfaBackupBytes = 0,
    this.otherPrivateBytes = 0,
    this.appInstallBytes,
  });

  /// SQLite 主库 + `-wal` + `-shm` 的实际占用。
  final int databaseBytes;

  /// OCR 流程产生的临时图片（区别于普通图片缓存，便于用户理解）。
  final int ocrCacheBytes;
  final int ocrCacheCount;

  /// 缓存目录中的其它图片（裁剪输出、插件中间图等）。
  final int imageCacheBytes;
  final int imageCacheCount;

  /// `zodiac_storage/knowledge_files` 正式附件。
  final int knowledgeAttachmentBytes;

  /// 普通业务备份文件。
  final int backupBytes;

  /// MFA 加密备份文件。
  final int mfaBackupBytes;

  /// 私有目录中其它文件（数据库之外的工具生成物等）。
  final int otherPrivateBytes;

  /// 应用本体（APK / IPA）大小。
  ///
  /// Android/iOS 都没有向应用自身提供「安装包/安装后占用」的可靠接口，
  /// 因此这里保持 `null`，界面显示「未知」，不猜测也不伪造。
  final int? appInstallBytes;

  /// 可安全清理的缓存（不含附件、备份、数据库与草稿）。
  int get clearableCacheBytes => ocrCacheBytes + imageCacheBytes;

  /// 应用私有数据合计（不含应用本体）。
  int get userDataBytes =>
      databaseBytes +
      knowledgeAttachmentBytes +
      backupBytes +
      mfaBackupBytes +
      otherPrivateBytes;

  int get totalKnownBytes => userDataBytes + clearableCacheBytes;

  bool get appInstallKnown => appInstallBytes != null;
}

/// 应用存储占用统计与缓存清理。
///
/// 统计口径（与报告一致）：
/// - 数据库：`zodiac_ops.db`、`-wal`、`-shm`；
/// - OCR 缓存 / 图片缓存：应用临时目录，按文件名前缀与扩展名区分；
/// - 知识库附件、备份、MFA 备份：`zodiac_storage` 下的三个专用子目录；
/// - 其它私有文件：私有根目录总大小减去上述子目录；
/// - 应用本体：平台未提供可靠接口，返回 `null`。
///
/// 清理只删除临时目录中「非近期写入、未被使用」的图片文件，
/// 不会触碰数据库、知识附件、备份、草稿与安全存储中的密钥。
class StorageUsageService {
  StorageUsageService({
    required AppDatabase database,
    required FileStorageService fileStorage,
    required TempFileService tempFiles,
  }) : _database = database,
       _fileStorage = fileStorage,
       _tempFiles = tempFiles;

  final AppDatabase _database;
  final FileStorageService _fileStorage;
  final TempFileService _tempFiles;

  Future<StorageUsage> compute() async {
    final databaseBytes = await _databaseBytes();
    final temp = await _tempFiles.summary();

    final root = await _fileStorage.rootDirectory();
    final attachments = await _directoryBytes(
      await _fileStorage.subDirectory(FileStorageService.knowledgeDirName),
    );
    final backups = await _directoryBytes(
      await _fileStorage.subDirectory(FileStorageService.backupDirName),
    );
    final mfaBackups = await _directoryBytes(
      await _fileStorage.subDirectory(FileStorageService.mfaBackupDirName),
    );
    final rootTotal = await _directoryBytes(root);
    final other = (rootTotal - attachments - backups - mfaBackups).clamp(
      0,
      rootTotal,
    );

    return StorageUsage(
      databaseBytes: databaseBytes,
      ocrCacheBytes: temp.ocrBytes,
      ocrCacheCount: temp.ocrCount,
      imageCacheBytes: temp.imageBytes,
      imageCacheCount: temp.imageCount,
      knowledgeAttachmentBytes: attachments,
      backupBytes: backups,
      mfaBackupBytes: mfaBackups,
      otherPrivateBytes: other,
    );
  }

  /// 清理可安全释放的缓存，返回实际释放的字节数。
  ///
  /// 同时把 SQLite WAL 截断（`wal_checkpoint(TRUNCATE)`），
  /// 减少 `-wal` 文件的残留占用。该操作不会删除任何业务数据。
  Future<int> clearCache() async {
    final freed = await _tempFiles.clearCache();
    await checkpointWal();
    return freed;
  }

  /// 启动时清理上次异常退出残留的过期临时文件。
  Future<int> cleanupOnStartup() async {
    return _tempFiles.cleanupExpired();
  }

  /// 截断 WAL 文件。调用方应确保当前没有进行中的批量写入。
  Future<void> checkpointWal() async {
    try {
      await _database.db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await _database.db.rawQuery('PRAGMA optimize');
    } on Object catch (error) {
      LoggerUtils.w('数据库 WAL 检查点失败：$error');
    }
  }

  Future<int> _databaseBytes() async {
    final dbPath = _database.db.path;
    var total = 0;
    for (final suffix in const <String>['', '-wal', '-shm']) {
      final file = File('$dbPath$suffix');
      total += await _fileBytes(file);
    }
    return total;
  }

  Future<int> _directoryBytes(Directory directory) async {
    if (!await directory.exists()) return 0;
    var total = 0;
    try {
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          total += await _fileBytes(entity);
        }
      }
    } on FileSystemException catch (error) {
      LoggerUtils.w('统计目录大小失败：${error.message}');
    }
    return total;
  }

  Future<int> _fileBytes(File file) async {
    try {
      final stat = await file.stat();
      return stat.type == FileSystemEntityType.file ? stat.size : 0;
    } on FileSystemException {
      return 0;
    }
  }

  /// 便于界面提示：把绝对路径转为仅文件名（不暴露隐私目录）。
  String displayNameOf(String path) => p.basename(path);
}
