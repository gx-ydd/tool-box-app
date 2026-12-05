import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/app/services/startup_maintenance_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/services/image_source_service.dart';
import 'package:zodiac/core/services/storage_usage_service.dart';
import 'package:zodiac/core/services/temp_file_service.dart';
import 'package:zodiac/core/utils/size_format.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_document_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_tag_dao.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_version_dao.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_attachment.dart';
import 'package:zodiac/features/knowledge_base/data/models/knowledge_version.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_attachment_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_category_service.dart';
import 'package:zodiac/features/knowledge_base/domain/services/knowledge_document_service.dart';

import 'helpers/test_env.dart';

/// V3.3.1 存储空间专项：临时文件生命周期、草稿/附件清理、占用统计。
void main() {
  late TestEnv env;
  late Directory tempDir;
  late Directory storageRoot;

  setUp(() async {
    env = await createTestEnv();
    tempDir = await Directory.systemTemp.createTemp('zodiac_temp_');
    storageRoot = await Directory.systemTemp.createTemp('zodiac_store_');
  });

  tearDown(() async {
    await env.dispose();
    for (final dir in <Directory>[tempDir, storageRoot]) {
      if (dir.existsSync()) await dir.delete(recursive: true);
    }
  });

  Future<File> writeFile(
    Directory dir,
    String name, {
    int bytes = 2048,
    Duration age = const Duration(hours: 2),
  }) async {
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(List<int>.filled(bytes, 7));
    final modified = DateTime.now().subtract(age);
    await file.setLastModified(modified);
    return file;
  }

  group('临时文件生命周期', () {
    test('统计只识别图片，并区分 OCR 前缀与其它图片', () async {
      await writeFile(tempDir, 'asset_ocr_1.jpg', bytes: 1024);
      await writeFile(tempDir, 'asset_ocr_pre_2.jpg', bytes: 2048);
      await writeFile(tempDir, 'cropped.png', bytes: 512);
      await writeFile(tempDir, 'notes.txt', bytes: 100);

      final service = TempFileService(directory: tempDir);
      final summary = await service.summary();

      expect(summary.ocrCount, 2);
      expect(summary.ocrBytes, 1024 + 2048);
      expect(summary.imageCount, 1);
      expect(summary.imageBytes, 512);
      expect(summary.totalBytes, 1024 + 2048 + 512);
    });

    test('启动清理删除过期图片，保留近期文件与非图片文件', () async {
      final staleOcr = await writeFile(
        tempDir,
        'asset_ocr_old.jpg',
        age: const Duration(hours: 30),
      );
      final staleImage = await writeFile(
        tempDir,
        'crop_old.png',
        age: const Duration(hours: 30),
      );
      final recent = await writeFile(
        tempDir,
        'asset_ocr_new.jpg',
        age: Duration.zero,
      );
      final text = await writeFile(tempDir, 'notes.txt');

      final service = TempFileService(directory: tempDir);
      final freed = await service.cleanupExpired();

      expect(freed, 2048 * 2);
      expect(staleOcr.existsSync(), isFalse);
      expect(staleImage.existsSync(), isFalse);
      expect(recent.existsSync(), isTrue, reason: '刚写入的文件不能删');
      expect(text.existsSync(), isTrue, reason: '非图片文件不属于缓存清理范围');
    });

    test('正在使用的文件不会被清理', () async {
      final inUse = await writeFile(tempDir, 'asset_ocr_in_use.jpg');
      final idle = await writeFile(tempDir, 'asset_ocr_idle.jpg');

      final service = TempFileService(directory: tempDir);
      service.markActive(inUse.path);
      await service.clearCache();

      expect(inUse.existsSync(), isTrue);
      expect(idle.existsSync(), isFalse);

      service.unmarkActive(inUse.path);
      await service.clearCache();
      expect(inUse.existsSync(), isFalse);
    });

    test('清理缓存会跳过最近 2 分钟内写入的文件', () async {
      final justWritten = await writeFile(
        tempDir,
        'asset_ocr_now.jpg',
        age: Duration.zero,
      );
      final older = await writeFile(
        tempDir,
        'asset_ocr_3min.jpg',
        age: const Duration(minutes: 3),
      );

      final service = TempFileService(directory: tempDir);
      final freed = await service.clearCache();

      expect(freed, 2048);
      expect(justWritten.existsSync(), isTrue);
      expect(older.existsSync(), isFalse);
    });
  });

  group('图片来源与缓存目录统一', () {
    test('选图归档文件可被统计、启动清理回收，且不触碰用户原图', () async {
      // 模拟用户相册原图（位于另一目录，绝不能被缓存清理删除）。
      final original = File(p.join(storageRoot.path, 'photo.jpg'));
      await original.writeAsBytes(List<int>.filled(4096, 3));

      final service = ImageSourceService(tempDirectory: tempDir);
      final archived = await service.persistToTemp(XFile(original.path));

      expect(
        p.basename(archived).startsWith(TempFileService.ocrFilePrefix),
        isTrue,
        reason: 'OCR 中间图必须使用统一前缀',
      );
      expect(File(archived).existsSync(), isTrue);

      final temp = TempFileService(directory: tempDir);
      expect((await temp.summary()).ocrCount, 1);

      // 模拟异常退出：把残留文件时间调老（超过 24 小时保留期）。
      await File(
        archived,
      ).setLastModified(DateTime.now().subtract(const Duration(hours: 30)));
      expect(await temp.cleanupExpired(), 4096);
      expect(File(archived).existsSync(), isFalse);
      expect(original.existsSync(), isTrue, reason: '用户相册原图不在清理范围');
    });
  });

  group('草稿清理', () {
    test('删除空白草稿，保留有内容的草稿', () async {
      final dao = KnowledgeDraftDao(env.database.db);
      final old = DateTime.now().subtract(const Duration(hours: 3));
      await dao.save(
        KnowledgeDraft(
          id: 'empty',
          title: '',
          content: '',
          createdAt: old,
          updatedAt: old,
        ),
      );
      await dao.save(
        KnowledgeDraft(
          id: 'recent-empty',
          title: '',
          content: '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
      await dao.save(
        KnowledgeDraft(
          id: 'with-text',
          title: '有标题',
          content: '正文',
          createdAt: old,
          updatedAt: old,
        ),
      );

      final removed = await dao.deleteEmpty();

      expect(removed, 1);
      expect(await dao.findById('empty'), isNull);
      expect(await dao.findById('recent-empty'), isNotNull);
      expect(await dao.findById('with-text'), isNotNull);
    });

    test('删除超过 30 天的草稿，保留近期草稿', () async {
      final dao = KnowledgeDraftDao(env.database.db);
      await dao.save(
        KnowledgeDraft(
          id: 'stale',
          title: '旧草稿',
          content: 'x',
          createdAt: DateTime.now().subtract(const Duration(days: 40)),
          updatedAt: DateTime.now().subtract(const Duration(days: 40)),
        ),
      );
      await dao.save(
        KnowledgeDraft(
          id: 'fresh',
          title: '新草稿',
          content: 'x',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      final removed = await dao.deleteUpdatedBefore(
        DateTime.now().subtract(const Duration(days: 30)),
      );

      expect(removed, 1);
      expect(await dao.findById('stale'), isNull);
      expect(await dao.findById('fresh'), isNotNull);
    });
  });

  group('附件孤立文件清理', () {
    late KnowledgeAttachmentService attachmentService;
    late KnowledgeFileDao fileDao;
    late KnowledgeDocumentService documentService;

    setUp(() {
      final categoryDao = KnowledgeCategoryDao(env.database.db);
      final documentDao = KnowledgeDocumentDao(env.database.db);
      final fileStorage = FileStorageService(root: storageRoot);
      fileDao = KnowledgeFileDao(env.database.db);
      attachmentService = KnowledgeAttachmentService(
        fileDao: fileDao,
        attachmentDao: KnowledgeAttachmentDao(env.database.db),
        fileStorage: fileStorage,
        maxAttachmentBytes: () => 20 * 1024 * 1024,
      );
      documentService = KnowledgeDocumentService(
        database: env.database,
        documentDao: documentDao,
        categoryService: KnowledgeCategoryService(
          categoryDao: categoryDao,
          documentDao: documentDao,
        ),
        categoryDao: categoryDao,
        tagDao: KnowledgeTagDao(env.database.db),
        versionDao: KnowledgeVersionDao(env.database.db),
        draftDao: KnowledgeDraftDao(env.database.db),
        attachmentDao: KnowledgeAttachmentDao(env.database.db),
        versionRetention: () => 20,
      );
    });

    test('被正式文档引用的附件不会被清理', () async {
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '带附件的文档',
          categoryId: 'other',
          content: '正文',
        ),
      );
      final source = File(p.join(tempDir.path, 'runbook.txt'));
      await source.writeAsString('运维手册内容');

      final attachment = await attachmentService.attach(
        documentId: document.id,
        sourcePath: source.path,
      );

      final removed = await attachmentService.purgeUnreferenced();

      expect(removed, 0);
      expect(await fileDao.findById(attachment.fileId), isNotNull);
    });

    test('解除引用后遗留的附件记录与实体文件会被清理', () async {
      final document = await documentService.create(
        KnowledgeDocumentInput(
          title: '附件清理验证',
          categoryId: 'other',
          content: '正文',
        ),
      );
      final source = File(p.join(tempDir.path, 'script.sh'));
      await source.writeAsString('#!/bin/sh\necho hi');
      final attachment = await attachmentService.attach(
        documentId: document.id,
        sourcePath: source.path,
      );
      final file = await fileDao.findById(attachment.fileId);
      expect(file, isNotNull);
      final absolute = await attachmentService.absolutePathOf(file!);
      expect(absolute, isNotNull);
      expect(File(absolute!).existsSync(), isTrue);

      // 模拟「解除关联时物理清理失败」：只删关联，保留文件记录与实体文件。
      await KnowledgeAttachmentDao(
        env.database.db,
      ).delete(documentId: document.id, fileId: attachment.fileId);

      final removed = await attachmentService.purgeUnreferenced();

      expect(removed, 1);
      expect(await fileDao.findById(attachment.fileId), isNull);
      expect(File(absolute).existsSync(), isFalse);
    });
  });

  group('存储占用统计与清理', () {
    test('统计数据库、附件、备份与缓存，并对应用本体返回未知', () async {
      final fileStorage = FileStorageService(root: storageRoot);
      final attachments = await fileStorage.subDirectory(
        FileStorageService.knowledgeDirName,
      );
      await writeFile(attachments, 'a.bin', bytes: 4096);
      final backups = await fileStorage.subDirectory(
        FileStorageService.backupDirName,
      );
      await writeFile(backups, 'b.zbk', bytes: 8192);
      await writeFile(tempDir, 'asset_ocr_x.jpg', bytes: 1024);

      // 统计口径包含数据库文件本身，因此这里使用真实文件数据库（内存库没有文件）。
      final fileDb = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: p.join(storageRoot.path, 'usage.db'),
      );
      addTearDown(fileDb.close);
      final service = StorageUsageService(
        database: fileDb,
        fileStorage: fileStorage,
        tempFiles: TempFileService(directory: tempDir),
      );
      final usage = await service.compute();

      expect(usage.databaseBytes, greaterThan(0));
      expect(usage.knowledgeAttachmentBytes, 4096);
      expect(usage.backupBytes, 8192);
      expect(usage.ocrCacheBytes, 1024);
      expect(usage.appInstallKnown, isFalse);
      expect(usage.clearableCacheBytes, 1024);
      expect(usage.totalKnownBytes, greaterThanOrEqualTo(4096 + 8192));
    });

    test('清理缓存只删除临时图片，不动数据库与附件', () async {
      final fileStorage = FileStorageService(root: storageRoot);
      final attachments = await fileStorage.subDirectory(
        FileStorageService.knowledgeDirName,
      );
      final attachment = await writeFile(
        attachments,
        'keep.bin',
        bytes: 4096,
        age: const Duration(days: 3),
      );
      final cache = await writeFile(
        tempDir,
        'asset_ocr_cache.jpg',
        bytes: 1024,
        age: const Duration(minutes: 10),
      );

      final service = StorageUsageService(
        database: env.database,
        fileStorage: fileStorage,
        tempFiles: TempFileService(directory: tempDir),
      );
      final freed = await service.clearCache();

      expect(freed, 1024);
      expect(cache.existsSync(), isFalse);
      expect(attachment.existsSync(), isTrue, reason: '正式附件不得被缓存清理删除');
    });
  });

  group('启动维护', () {
    test('汇总清理过期临时文件、空草稿与孤立附件', () async {
      final fileStorage = FileStorageService(root: storageRoot);
      final draftDao = KnowledgeDraftDao(env.database.db);
      await draftDao.save(
        KnowledgeDraft(
          id: 'empty',
          title: '',
          content: '',
          createdAt: DateTime.now().subtract(const Duration(hours: 5)),
          updatedAt: DateTime.now().subtract(const Duration(hours: 5)),
        ),
      );
      final cache = await writeFile(
        tempDir,
        'asset_ocr_old.jpg',
        age: const Duration(hours: 30),
      );
      final fileDao = KnowledgeFileDao(env.database.db);
      await fileDao.insert(
        KnowledgeFile(
          id: 'orphan-file',
          storagePath: 'knowledge_files/orphan.txt',
          originalName: 'orphan.txt',
          fileSizeBytes: 10,
          sha256: 'x',
          storageStatus: KnowledgeFileStatus.available,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      final result = await StartupMaintenanceService(
        tempFiles: TempFileService(directory: tempDir),
        draftDao: draftDao,
        attachmentService: KnowledgeAttachmentService(
          fileDao: fileDao,
          attachmentDao: KnowledgeAttachmentDao(env.database.db),
          fileStorage: fileStorage,
          maxAttachmentBytes: () => 20 * 1024 * 1024,
        ),
      ).run();

      expect(result.tempBytesFreed, 2048);
      expect(cache.existsSync(), isFalse);
      expect(result.emptyDraftsRemoved, 1);
      expect(result.orphanAttachmentsRemoved, 1);
      expect(result.hasWork, isTrue);
    });
  });

  group('容量格式化', () {
    test('按 1024 进制输出可读文本', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1024), '1 KB');
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(1048576), '1 MB');
      expect(formatBytes(42 * 1024 * 1024), '42 MB');
    });
  });
}
