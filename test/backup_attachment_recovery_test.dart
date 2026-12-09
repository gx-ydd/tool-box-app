import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/localization/app_l10n.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/utils/hash_utils.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/backup/domain/services/business_backup_service.dart';

/// R12 / F03 / F04：数据库已提交但附件没写完时应用被杀掉，重启后必须能续写；
/// 续写与提交都必须校验哈希，绝不覆盖用户原有附件。
void main() {
  late Directory workDir;
  late AppDatabase database;
  late FileStorageService fileStorage;
  late BusinessBackupService service;

  setUp(() async {
    LoggerUtils.configure(enableVerbose: false);
    // 恢复摘要与告警按当前语言生成，这里固定简体中文断言文案。
    AppL10n.debugLocale = const Locale('zh');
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
    bool dbCommitted = true,
    String operationId = 'op-test-1',
  }) async {
    final backupDir = await fileStorage.subDirectory(
      FileStorageService.backupDirName,
    );
    final staging = Directory(
      p.join(backupDir.path, 'restore_staging_$operationId'),
    );
    await staging.create(recursive: true);
    final manifest = <String, Object?>{
      'operation_id': operationId,
      'db_committed': dbCommitted,
      'files': <Map<String, Object?>>[],
    };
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
    expect(result.conflicts, 0);
    expect(result.isComplete, isTrue);
    expect(await staging.exists(), isFalse, reason: '全部落位后应清理暂存目录');

    final target = await fileStorage.resolve('knowledge_files/doc-2.bin');
    expect(await target.readAsString(), 'attachment-two');
  });

  test('目标文件存在且哈希一致：视为已恢复，不重复复制', () async {
    final existing = await fileStorage.resolve('knowledge_files/doc-1.bin');
    await existing.parent.create(recursive: true);
    await existing.writeAsString('from-backup', flush: true);
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'from-backup'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.skipped, 1);
    expect(result.restored, 0);
    expect(result.conflicts, 0);
    expect(await staging.exists(), isFalse);
  });

  test('目标存在但内容不同：判定为用户文件冲突，保留原文件且不算跳过成功', () async {
    final existing = await fileStorage.resolve('knowledge_files/doc-1.bin');
    await existing.parent.create(recursive: true);
    await existing.writeAsString('user-original-content', flush: true);
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'from-backup'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.conflicts, 1, reason: '内容不同必须单独计数');
    expect(result.skipped, 0, reason: '不能把损坏/冲突算成跳过成功');
    expect(result.restored, 0);
    expect(
      await existing.readAsString(),
      'user-original-content',
      reason: '恢复是合并语义，绝不覆盖用户原有附件',
    );
    expect(await staging.exists(), isTrue, reason: '冲突时保留暂存副本以便人工处理');
  });

  test('目标存在但是本次恢复的半截副本：补齐并校验通过', () async {
    const full = 'attachment-two-full-content';
    final existing = await fileStorage.resolve('knowledge_files/doc-2.bin');
    await existing.parent.create(recursive: true);
    // 模拟「复制过程中异常中断」：目标只有前缀。
    await existing.writeAsString(full.substring(0, 8), flush: true);
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-2.bin', content: full),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.restored, 1);
    expect(result.conflicts, 0);
    expect(await existing.readAsString(), full);
    expect(await staging.exists(), isFalse);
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

  test('数据库事务未提交的清单不会被当作正式恢复执行', () async {
    final staging = await prepareStaging(
      dbCommitted: false,
      files: <({String path, String content})>[
        (path: 'knowledge_files/doc-1.bin', content: 'orphan'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    expect(result.discarded, 1);
    expect(result.restored, 0);
    expect(await staging.exists(), isFalse);
    final target = await fileStorage.resolve('knowledge_files/doc-1.bin');
    expect(await target.exists(), isFalse, reason: '事务回滚后写入只会产生孤立附件，必须拒绝');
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

  test('重复恢复幂等：已落位的附件只做哈希校验，不重复写入', () async {
    final files = <({String path, String content})>[
      (path: 'knowledge_files/doc-1.bin', content: 'attachment-one'),
    ];
    final first = await prepareStaging(files: files);
    final firstResult = await service.recoverInterruptedAttachments();
    expect(firstResult.restored, 1);
    expect(await first.exists(), isFalse);

    final target = await fileStorage.resolve('knowledge_files/doc-1.bin');
    final modifiedBefore = await target.lastModified();

    // 再放一份同样的清单（例如崩溃前写了一半的目录被重新发现）。
    final second = await prepareStaging(files: files, operationId: 'op-test-2');
    final secondResult = await service.recoverInterruptedAttachments();

    expect(secondResult.restored, 0);
    expect(secondResult.skipped, 1);
    expect(secondResult.conflicts, 0);
    expect(await second.exists(), isFalse);
    expect(await target.lastModified(), modifiedBefore, reason: '内容一致时不应重写文件');
  });

  test('清单内的越界路径与非法暂存文件名被拒绝', () async {
    final staging = await prepareStaging(
      files: <({String path, String content})>[
        (path: '../../etc/passwd', content: 'nope'),
      ],
    );

    final result = await service.recoverInterruptedAttachments();

    // 非法路径整条被丢弃 → 清单里没有可用条目 → 视为无法续写并清理。
    expect(result.restored, 0);
    expect(await staging.exists(), isFalse);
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

    test('附件冲突必须出现在摘要中，且计入部分成功', () {
      const result = BackupRestoreResult(
        imported: <String, int>{'tasks': 1},
        skipped: <String, int>{},
        failed: <String, int>{},
        conflictFiles: 2,
        status: 'partial_success',
      );
      expect(result.summary, contains('附件冲突 2 个'));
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
