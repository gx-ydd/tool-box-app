import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/file_storage_service.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/dao/knowledge_attachment_dao.dart';
import '../../data/models/knowledge_attachment.dart';

/// 知识附件服务。
///
/// 安全约定：
/// - 文件保存在应用私有目录，数据库只保存相对路径与哈希；
/// - 导入时校验文件大小、扩展名与路径安全性；
/// - 只有当前文档、历史版本与草稿都不再引用时才清理实体文件。
class KnowledgeAttachmentService {
  KnowledgeAttachmentService({
    required KnowledgeFileDao fileDao,
    required KnowledgeAttachmentDao attachmentDao,
    required FileStorageService fileStorage,
    required int Function() maxAttachmentBytes,
  }) : _fileDao = fileDao,
       _attachmentDao = attachmentDao,
       _fileStorage = fileStorage,
       _maxAttachmentBytes = maxAttachmentBytes;

  final KnowledgeFileDao _fileDao;
  final KnowledgeAttachmentDao _attachmentDao;
  final FileStorageService _fileStorage;
  final int Function() _maxAttachmentBytes;

  /// 允许的附件类型（兼顾文档、图片与常见运维配置文件）。
  static const Set<String> allowedExtensions = <String>{
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
    '.gif',
    '.pdf',
    '.txt',
    '.md',
    '.markdown',
    '.log',
    '.json',
    '.yaml',
    '.yml',
    '.conf',
    '.ini',
    '.csv',
    '.xml',
    '.zip',
    '.doc',
    '.docx',
    '.xls',
    '.xlsx',
    '.pptx',
    '.sh',
    '.ps1',
  };

  Future<List<KnowledgeAttachment>> listByDocument(String documentId) =>
      _attachmentDao.listByDocument(documentId);

  Future<KnowledgeAttachment> attach({
    required String documentId,
    required String sourcePath,
    String? displayName,
  }) async {
    final file = File(sourcePath);
    if (!await file.exists()) {
      throw const AppException(AppErrorType.validation, '所选文件不存在或已被移动');
    }
    final length = await file.length();
    final limit = _maxAttachmentBytes();
    if (length <= 0) {
      throw const AppException(AppErrorType.validation, '文件内容为空');
    }
    if (length > limit) {
      throw AppException(
        AppErrorType.validation,
        '附件超过 ${(limit / (1024 * 1024)).toStringAsFixed(0)}MB 上限',
      );
    }
    final extension = p.extension(file.path).toLowerCase();
    if (!allowedExtensions.contains(extension)) {
      throw AppException(
        AppErrorType.validation,
        '不支持的附件类型：${extension.isEmpty ? '未知' : extension}',
      );
    }

    final sha256 = await HashUtils.hashFile(file.path);
    final existing = await _fileDao.findByHash(sha256, length);
    KnowledgeFile record;
    if (existing != null &&
        existing.storageStatus == KnowledgeFileStatus.available &&
        await _fileStorage.exists(existing.storagePath)) {
      record = existing;
    } else {
      final relative = await _fileStorage.saveFileCopy(
        subdirectory: FileStorageService.knowledgeDirName,
        fileName: FileStorageService.sanitizeFileName(p.basename(file.path)),
        source: file,
      );
      final now = DateTime.now();
      record = KnowledgeFile(
        id: IdUtils.next(),
        storagePath: relative,
        originalName: FileStorageService.sanitizeFileName(
          p.basename(file.path),
        ),
        mimeType: _guessMimeType(extension),
        extension: extension,
        fileSizeBytes: length,
        sha256: sha256,
        storageStatus: KnowledgeFileStatus.available,
        createdAt: now,
        updatedAt: now,
      );
      await _fileDao.insert(record);
    }

    await _attachmentDao.insert(
      id: IdUtils.next(),
      documentId: documentId,
      fileId: record.id,
      displayName: displayName?.trim().isEmpty ?? true
          ? null
          : displayName!.trim(),
    );
    final attachments = await _attachmentDao.listByDocument(documentId);
    return attachments.firstWhere(
      (item) => item.fileId == record.id,
      orElse: () => KnowledgeAttachment(
        id: record.id,
        documentId: documentId,
        fileId: record.id,
        createdAt: DateTime.now(),
        file: record,
      ),
    );
  }

  /// 解除文档与附件的关联；无引用时清理实体文件。
  Future<void> detach({
    required String documentId,
    required String fileId,
  }) async {
    await _attachmentDao.delete(documentId: documentId, fileId: fileId);
    await _cleanupIfUnused(fileId);
  }

  /// 清理没有任何引用的附件文件（可安全重复执行）。
  Future<int> cleanupOrphans() async {
    var removed = 0;
    for (final file in await _fileDao.listUnavailable()) {
      if (await _fileDao.isReferenced(file.id)) continue;
      await _fileStorage.deleteQuietly(file.storagePath);
      await _fileDao.delete(file.id);
      removed++;
    }
    return removed;
  }

  /// 清理「文件记录存在但当前文档、历史版本与草稿都不再引用」的附件。
  ///
  /// 与 [cleanupOrphans] 的差异：覆盖状态为 available 的孤立文件
  /// （例如解除关联时清理失败、导入中断后遗留）。只在应用启动且没有
  /// 进行中的附件写入时调用，避免误删正在创建的文件。
  Future<int> purgeUnreferenced() async {
    var removed = 0;
    for (final file in await _fileDao.listAll()) {
      if (await _fileDao.isReferenced(file.id)) continue;
      await _fileStorage.deleteQuietly(file.storagePath);
      await _fileDao.delete(file.id);
      removed++;
    }
    return removed;
  }

  Future<void> _cleanupIfUnused(String fileId) async {
    if (await _fileDao.isReferenced(fileId)) return;
    final file = await _fileDao.findById(fileId);
    if (file == null) return;
    try {
      await _fileStorage.deleteQuietly(file.storagePath);
      await _fileDao.delete(fileId);
    } on Object catch (error) {
      LoggerUtils.w('清理附件失败：$error');
      await _fileDao.updateStatus(fileId, KnowledgeFileStatus.error);
    }
  }

  Future<List<int>?> readBytes(KnowledgeFile file) async {
    return _fileStorage.readBytes(file.storagePath);
  }

  Future<String?> absolutePathOf(KnowledgeFile file) async {
    try {
      return (await _fileStorage.resolve(file.storagePath)).path;
    } on Object {
      return null;
    }
  }

  /// 校验文件的 SHA256 是否与记录一致（用于附件完整性检查）。
  Future<bool> verifyIntegrity(KnowledgeFile file) async {
    final path = await absolutePathOf(file);
    if (path == null) return false;
    try {
      final hash = await HashUtils.hashFile(path);
      return hash == file.sha256;
    } on Object {
      return false;
    }
  }

  static String? _guessMimeType(String extension) {
    switch (extension) {
      case '.png':
        return 'image/png';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      case '.pdf':
        return 'application/pdf';
      case '.json':
        return 'application/json';
      case '.md':
      case '.markdown':
        return 'text/markdown';
      case '.txt':
      case '.log':
      case '.conf':
      case '.ini':
      case '.sh':
      case '.ps1':
        return 'text/plain';
      case '.csv':
        return 'text/csv';
      case '.zip':
        return 'application/zip';
      default:
        return null;
    }
  }
}
