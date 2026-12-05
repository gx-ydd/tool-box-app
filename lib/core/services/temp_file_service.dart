import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/logger_utils.dart';

/// 临时图片缓存摘要。
class TempCacheSummary {
  const TempCacheSummary({
    this.ocrBytes = 0,
    this.ocrCount = 0,
    this.imageBytes = 0,
    this.imageCount = 0,
    this.staleCount = 0,
  });

  /// OCR 流程产生的临时图片（前缀 `asset_ocr_`）。
  final int ocrBytes;
  final int ocrCount;

  /// 临时目录里的其它图片（裁剪输出、第三方插件中间图等）。
  final int imageBytes;
  final int imageCount;

  /// 超过保留时长、可被清理的文件数。
  final int staleCount;

  int get totalBytes => ocrBytes + imageBytes;

  bool get isEmpty => ocrCount == 0 && imageCount == 0;

  TempCacheSummary operator -(TempCacheSummary other) => TempCacheSummary(
    ocrBytes: (ocrBytes - other.ocrBytes).clamp(0, ocrBytes),
    ocrCount: (ocrCount - other.ocrCount).clamp(0, ocrCount),
    imageBytes: (imageBytes - other.imageBytes).clamp(0, imageBytes),
    imageCount: (imageCount - other.imageCount).clamp(0, imageCount),
  );
}

/// 应用缓存目录中的临时文件生命周期管理。
///
/// 约定（V3.3.1 体积优化）：
/// - 只处理**本应用专用缓存目录**下的图片文件，绝不触碰用户相册原图；
/// - OCR 相关临时文件统一使用 `asset_ocr_` 前缀，便于精确识别与清理；
/// - 正在使用的文件通过 [markActive] 登记，清理时跳过；
/// - 最近 [keepRecent] 内写入的文件同样跳过，避免与进行中的识别流程竞争；
/// - 应用异常退出后，上次残留的过期文件会在下次启动时由 [cleanupExpired] 清理。
class TempFileService {
  TempFileService({Directory? directory}) : _directoryOverride = directory;

  /// 专用临时缓存目录名（位于 getTemporaryDirectory() 之下）。
  ///
  /// 与 [ImageSourceService] 的写入位置保持一致：所有 OCR 中间图集中在一个
  /// 目录，统计与清理不会漏掉，也不会误扫同级的其它插件缓存。
  static const String cacheDirName = 'zodiac_temp';

  /// 拍照/相册拷贝、裁剪输出、预处理临时图的统一前缀。
  static const String ocrFilePrefix = 'asset_ocr_';

  /// 图片扩展名白名单，避免误删同目录下的非图片临时文件。
  static const Set<String> _imageExtensions = <String>{
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.heic',
    '.heif',
    '.bmp',
  };

  final Directory? _directoryOverride;

  /// 当前仍被识别流程使用的文件绝对路径。
  final Set<String> _active = <String>{};

  Directory? _cachedDir;

  void markActive(String? path) {
    if (path == null || path.isEmpty) return;
    _active.add(p.normalize(path));
  }

  void unmarkActive(String? path) {
    if (path == null || path.isEmpty) return;
    _active.remove(p.normalize(path));
  }

  bool isActive(String path) => _active.contains(p.normalize(path));

  Future<Directory> _ensureDirectory() async {
    final cached = _cachedDir;
    if (cached != null) return cached;
    final override = _directoryOverride;
    if (override != null) {
      _cachedDir = override;
      return override;
    }
    final base = await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, cacheDirName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedDir = dir;
    return dir;
  }

  Future<List<FileSystemEntity>> _listFiles() async {
    final dir = await _ensureDirectory();
    if (!await dir.exists()) return const <FileSystemEntity>[];
    try {
      return await dir.list().toList();
    } on FileSystemException catch (error) {
      LoggerUtils.w('读取缓存目录失败：${error.message}');
      return const <FileSystemEntity>[];
    }
  }

  bool _isImage(File file) {
    final extension = p.extension(file.path).toLowerCase();
    return _imageExtensions.contains(extension);
  }

  bool _isOcrTemp(File file) => p.basename(file.path).startsWith(ocrFilePrefix);

  /// 统计缓存大小（不删除任何文件）。
  Future<TempCacheSummary> summary({
    Duration maxAge = const Duration(hours: 24),
  }) async {
    final now = DateTime.now();
    var ocrBytes = 0;
    var ocrCount = 0;
    var imageBytes = 0;
    var imageCount = 0;
    var staleCount = 0;
    for (final entity in await _listFiles()) {
      if (entity is! File) continue;
      if (!_isImage(entity)) continue;
      final stat = await _statOf(entity);
      if (stat == null) continue;
      if (_isOcrTemp(entity)) {
        ocrBytes += stat.size;
        ocrCount++;
      } else {
        imageBytes += stat.size;
        imageCount++;
      }
      if (now.difference(stat.modified) > maxAge && !isActive(entity.path)) {
        staleCount++;
      }
    }
    return TempCacheSummary(
      ocrBytes: ocrBytes,
      ocrCount: ocrCount,
      imageBytes: imageBytes,
      imageCount: imageCount,
      staleCount: staleCount,
    );
  }

  /// 清理超过保留时长的临时文件（启动时调用）。
  ///
  /// 返回释放的字节数。正在使用或刚写入的文件不会被删除。
  Future<int> cleanupExpired({
    Duration maxAge = const Duration(hours: 24),
    Duration keepRecent = const Duration(minutes: 2),
  }) async {
    return _deleteWhere(maxAge: maxAge, keepRecent: keepRecent, onlyOcr: false);
  }

  /// 清理全部可清理的临时图片（设置页「清理缓存」）。
  ///
  /// 与 [cleanupExpired] 的区别：忽略 [maxAge]，但仍跳过正在使用与最近写入的文件。
  Future<int> clearCache({
    Duration keepRecent = const Duration(minutes: 2),
  }) async {
    return _deleteWhere(
      maxAge: Duration.zero,
      keepRecent: keepRecent,
      onlyOcr: false,
    );
  }

  Future<int> _deleteWhere({
    required Duration maxAge,
    required Duration keepRecent,
    required bool onlyOcr,
  }) async {
    final now = DateTime.now();
    var freed = 0;
    for (final entity in await _listFiles()) {
      if (entity is! File) continue;
      if (!_isImage(entity)) continue;
      if (onlyOcr && !_isOcrTemp(entity)) continue;
      if (isActive(entity.path)) continue;
      final stat = await _statOf(entity);
      if (stat == null) continue;
      if (now.difference(stat.modified) < keepRecent) continue;
      if (maxAge > Duration.zero && now.difference(stat.modified) <= maxAge) {
        continue;
      }
      try {
        await entity.delete();
        freed += stat.size;
      } on FileSystemException catch (error) {
        LoggerUtils.w('删除临时文件失败：${error.message}');
      }
    }
    return freed;
  }

  Future<FileStat?> _statOf(File file) async {
    try {
      return await file.stat();
    } on FileSystemException {
      return null;
    }
  }
}
