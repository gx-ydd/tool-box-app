import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';

/// 应用私有文件存储。
///
/// 约定：
/// - 数据库只保存**相对沙盒路径**，不保存依赖设备的绝对路径；
/// - 所有来自外部的文件名必须清洗，禁止路径穿越；
/// - 附件不进入 SQLite BLOB。
class FileStorageService {
  FileStorageService({Directory? root}) : _rootOverride = root;

  final Directory? _rootOverride;

  Directory? _root;

  static const String knowledgeDirName = 'knowledge_files';
  static const String backupDirName = 'backups';
  static const String mfaBackupDirName = 'mfa_backups';

  Future<Directory> _ensureRoot() async {
    final cached = _root;
    if (cached != null) return cached;
    final base = _rootOverride ?? await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'zodiac_storage'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _root = dir;
    return dir;
  }

  /// 应用私有存储根目录（知识附件、备份、MFA 备份都在其下）。
  Future<Directory> rootDirectory() => _ensureRoot();

  Future<Directory> subDirectory(String name) async {
    final root = await _ensureRoot();
    final dir = Directory(p.join(root.path, name));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 清洗文件名：移除分隔符、控制字符与上跳路径。
  static String sanitizeFileName(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last.trim();
    final cleaned = base
        .replaceAll(RegExp(r'[\x00-\x1F<>:"|?*]'), '_')
        .replaceAll(RegExp(r'^\.+'), '')
        .trim();
    if (cleaned.isEmpty) return 'file';
    return cleaned.length > 120
        ? cleaned.substring(cleaned.length - 120)
        : cleaned;
  }

  /// 保存字节到指定子目录，返回相对根目录的路径。
  Future<String> saveBytes({
    required String subdirectory,
    required String fileName,
    required List<int> bytes,
  }) async {
    final dir = await subDirectory(subdirectory);
    final safeName = sanitizeFileName(fileName);
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final target = File(p.join(dir.path, '${timestamp}_$safeName'));
    await target.writeAsBytes(bytes, flush: true);
    return p.relative(target.path, from: (await _ensureRoot()).path);
  }

  /// 保存文件副本，返回相对路径。
  Future<String> saveFileCopy({
    required String subdirectory,
    required String fileName,
    required File source,
  }) async {
    final dir = await subDirectory(subdirectory);
    final safeName = sanitizeFileName(fileName);
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final target = File(p.join(dir.path, '${timestamp}_$safeName'));
    await source.copy(target.path);
    return p.relative(target.path, from: (await _ensureRoot()).path);
  }

  /// 解析相对路径为绝对文件；越界路径直接拒绝。
  Future<File> resolve(String relativePath) async {
    final root = await _ensureRoot();
    final normalized = p.normalize(p.join(root.path, relativePath));
    if (!p.isWithin(root.path, normalized)) {
      throw const AppException(AppErrorType.validation, '文件路径不合法');
    }
    return File(normalized);
  }

  Future<Uint8List?> readBytes(String relativePath) async {
    try {
      final file = await resolve(relativePath);
      if (!await file.exists()) return null;
      return file.readAsBytes();
    } on Object catch (error) {
      LoggerUtils.w('读取本地文件失败：$error');
      return null;
    }
  }

  Future<bool> deleteQuietly(String relativePath) async {
    try {
      final file = await resolve(relativePath);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
    } on Object catch (error) {
      LoggerUtils.w('删除本地文件失败：$error');
    }
    return false;
  }

  Future<bool> exists(String relativePath) async {
    try {
      return await (await resolve(relativePath)).exists();
    } on Object {
      return false;
    }
  }
}
