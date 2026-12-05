import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/backup/domain/services/business_backup_service.dart';

void main() {
  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late AppDatabase sourceDb;
  late AppDatabase targetDb;
  var afterRestoreCalls = 0;

  Future<AppDatabase> openDb(String name) => AppDatabase.open(
    factory: databaseFactoryFfi,
    path: p.join(tempDir.path, '$name.db'),
  );

  BusinessBackupService buildService(AppDatabase database) =>
      BusinessBackupService(
        database: database.db,
        fileStorage: FileStorageService(root: tempDir),
        encryptionService: EncryptionService(),
        recordDao: BackupRecordDao(database.db),
        afterRestore: () async {
          afterRestoreCalls++;
        },
      );

  Future<void> insertTask(Database db, String id, String title) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('tasks', <String, Object?>{
      'id': id,
      'title': title,
      'category_id': 'other',
      'repeat_type': 'none',
      'initial_reminder_at': now,
      'timezone': 'Asia/Shanghai',
      'task_chain_id': id,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zodiac_backup_test');
    afterRestoreCalls = 0;
    sourceDb = await openDb('source');
    targetDb = await openDb('target');
    await insertTask(sourceDb.db, 'task-a', '源库任务A');
    await insertTask(sourceDb.db, 'task-b', '源库任务B');
    // 目标库已存在 task-a（应跳过）与 task-c（应保留）。
    await insertTask(targetDb.db, 'task-a', '目标库同名ID任务');
    await insertTask(targetDb.db, 'task-c', '目标库任务C');
  });

  tearDown(() async {
    await sourceDb.close();
    await targetDb.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('导出加密备份并合并恢复：跳过重复、保留本地数据、触发通知重注册', () async {
    final source = buildService(sourceDb);
    final file = await source.export(password: 'Strong-Passw0rd!');
    expect(await file.exists(), isTrue);

    final preview = await source.inspect(file);
    expect(preview.itemCount['tasks'], 2);
    expect(preview.totalItems, greaterThan(0));

    final target = buildService(targetDb);
    final result = await target.restore(
      file: file,
      password: 'Strong-Passw0rd!',
    );
    expect(result.imported['tasks'], 1, reason: '只应导入 task-b');
    expect(result.skipped['tasks'], 1, reason: 'task-a 已存在应跳过');
    expect(result.failedTotal, 0);
    expect(afterRestoreCalls, 1);

    final rows = await targetDb.db.query('tasks', orderBy: 'id');
    expect(
      rows.map((row) => row['id']),
      containsAll(<String>['task-a', 'task-b', 'task-c']),
    );
    final duplicated = rows.firstWhere((row) => row['id'] == 'task-a');
    expect(duplicated['title'], '目标库同名ID任务');
  });

  test('密码错误时不会修改目标数据库', () async {
    final source = buildService(sourceDb);
    final file = await source.export(password: 'Strong-Passw0rd!');
    final target = buildService(targetDb);

    await expectLater(
      target.restore(file: file, password: 'wrong-password'),
      throwsA(isA<AppException>()),
    );
    final rows = await targetDb.db.query('tasks');
    expect(rows.length, 2);
    expect(afterRestoreCalls, 0);
  });

  test('备份记录记录导出与恢复状态', () async {
    final source = buildService(sourceDb);
    final file = await source.export(password: 'Strong-Passw0rd!');
    final records = await source.records();
    expect(records.first.operationType, 'export');
    expect(records.first.status, 'success');
    expect(records.first.fileSha256, isNotNull);

    final target = buildService(targetDb);
    await target.restore(file: file, password: 'Strong-Passw0rd!');
    final targetRecords = await target.records();
    expect(
      targetRecords.any((item) => item.operationType == 'restore'),
      isTrue,
    );
  });

  test('解密后的备份不包含 MFA 相关表与密钥', () async {
    final source = buildService(sourceDb);
    final file = await source.export(password: 'Strong-Passw0rd!');
    final verified = await source.verify(
      file: file,
      password: 'Strong-Passw0rd!',
    );
    final tables = (verified.payload['tables'] as Map).keys
        .map((key) => '$key')
        .toSet();
    expect(tables.contains('tasks'), isTrue);
    expect(tables.contains('mfa_accounts'), isFalse);
    expect(tables.contains('mfa_categories'), isFalse);
    expect(tables.contains('asset_mfa_relations'), isFalse);
    final raw = await file.readAsString();
    // 文件本身是加密的，明文数据不应出现在文件中。
    expect(raw.contains('源库任务A'), isFalse);
  });
}
