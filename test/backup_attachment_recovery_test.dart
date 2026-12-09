import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/utils/hash_utils.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/backup/domain/services/business_backup_service.dart';

/// R12：数据库已提交但附件没写完时应用被杀掉，重启后必须能续写。
void main() {
  late Directory workDir;
  late AppDatabase database;
  late FileStorageService fileStorage;
  late BusinessBackupService service;

  setUp(() async {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
    workDir = await Directory.systemTemp.createTemp('zodiac_backup_recovery');
    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: p.join(workDir.path, 'backup.db'),
    );
    fileStorage = FileStorageService(root: workDir);
    service = BusinessBackupService(
      database: database.db,
      fileStorage: fileStorage,
      encryptionService: EncryptionService(),
      recordDao: BackupRecordDao(database.db),
      afterRestore: () async {},
    );
  });

  tearDown(() async {
    await database.close();
    if (await workDir.exists()) {
      await workDir.delete(recursive: true);
    }
  });

  /// 在暂存目录写入清单与暂存文件（模拟上一次恢复被中断）。
  Future<Directory> prepareStaging({
    required List<({String path, String content})> files,
    bool withManifest = true,
  }) async {
    final backupDir = await fileStorage.subDirectory(
      FileStorageService.backupDirName,
    );
    final staging = Directory(p.join(backupDir.path, 'restore_staging_test1'));
    await staging.create(recursive: true);
    final manifest = <String, Object?>{'files': <Map<String, Object?>>[]};
    for (var index = 0; index < files.length; index++) {
      final item = files[index];
      final bytes = utf8.encode(item.content);
      await File(
        p.join(staging.path, '$index.bin'),
      ).writeAsBytes(bytes, flush: true);
      (manifest['files'] as List).add(<String, Object?>{
        'path': item.path,
        'sha256': HashUtils.sha256Hex(bytes),
        'staged': '$index.bin',
      });
    }
    if (withManifest) {
      await File(
        p.join(staging.path, 'manifest.json'),
      ).writeAsString(jsonEncode(manifest), flush: true);
    }
    return staging;
  }

  test('按清单续写缺失附件，全部成功后才清理暂存目录', () async {
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'attachment-one'),
        (path: 'knowledge_files/doc-2.bin', content: 'attachment-two'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.restored, 2);
    expect(result.failed, 0);
    expect(result.isComplete, isTrue);
    expect(await staging.exists(), isFalse, reason: '全部落位后应清理暂存目录');

    final target = await fileStorage.resolve('knowledge_files/doc-2.bin');
    expect(await target.readAsString(), 'attachment-two');
  });

  test('已存在的附件跳过，不覆盖用户文件', () async {
    // 直接写到目标相对路径（saveBytes 会加时间戳前缀，不适合构造「已存在」）。
    final existing = await fileStorage.resolve('knowledge_files/doc-1.bin');
    await existing.parent.create(recursive: true);
    await existing.writeAsString('original-content', flush: true);
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'from-backup'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.skipped, 1);
    expect(result.restored, 0);
    final target = await fileStorage.resolve('knowledge_files/doc-1.bin');
    expect(
      await target.readAsString(),
      'original-content',
      reason: '恢复是合并语义，不得覆盖已有附件',
    );
    expect(await staging.exists(), isFalse);
  });

  test('缺少清单的残留目录直接清理，不会误判为可续写', () async {
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'orphan'),
      ],
      withManifest: false,
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.discarded, 1);
    expect(result.restored, 0);
    expect(await staging.exists(), isFalse);
    final target = await fileStorage.resolve('knowledge_files/doc-1.bin');
    expect(await target.exists(), isFalse, reason: '没有清单不敢猜归属');
  });

  test('暂存文件校验失败时保留目录，便于下次重试', () async {
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'ok'),
      ],
    );
    // 篡改暂存文件内容，使 SHA256 对不上。
    await File(
      p.join(staging.path, '0.bin'),
    ).writeAsString('tampered', flush: true);

    final result = await service.recoverInterruptedAttachments();

    expect(result.failed, 1);
    expect(result.isComplete, isFalse);
    expect(await staging.exists(), isTrue, reason: '还有失败项时必须保留清单与暂存文件以便重试');
    final target = await fileStorage.resolve('knowledge_files/doc-1.bin');
    expect(await target.exists(), isFalse);
  });

  group('恢复状态语义', () {
    test('全文索引失败必须算部分成功，且摘要说明原因', () {
      const result = BackupRestoreResult(
        imported: <String, int>{'tasks': 3},
        skipped: <String, int>{},
        failed: <String, int>{},
        status: 'partial_success',
        ftsFailed: true,
        ftsRebuilt: false,
      );

      expect(result.isPartial, isTrue);
      expect(result.summary, contains('搜索索引待重建'));
    });

    test('通知未同步也算部分成功', () {
      const result = BackupRestoreResult(
        imported: <String, int>{'tasks': 1},
        skipped: <String, int>{},
        failed: <String, int>{},
        status: 'partial_success',
        notificationsSynced: false,
      );
      expect(result.summary, contains('提醒待重新同步'));
    });

    test('全部完成时状态为 success 且摘要不包含告警', () {
      const result = BackupRestoreResult(
        imported: <String, int>{'tasks': 1},
        skipped: <String, int>{'tasks': 2},
        failed: <String, int>{},
        ftsRebuilt: true,
      );
      expect(result.isPartial, isFalse);
      expect(result.summary, isNot(contains('部分成功')));
      expect(result.summary, contains('跳过已存在 2 条'));
    });
  });
}
