import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/constants/app_constants.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/database/schema_v5.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/security/encryption_service.dart';
import 'package:zodiac/core/services/file_storage_service.dart';
import 'package:zodiac/core/utils/date_time_utils.dart';
import 'package:zodiac/core/utils/hash_utils.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/backup/domain/services/business_backup_service.dart';

const String _password = 'Strong-Passw0rd!';

/// 一套隔离的备份环境。
class _BackupHarness {
  _BackupHarness({
    required this.directory,
    required this.database,
    required this.fileStorage,
    required this.service,
    required this.recordDao,
  });

  final Directory directory;
  final AppDatabase database;
  final FileStorageService fileStorage;
  final BusinessBackupService service;
  final BackupRecordDao recordDao;

  Future<void> dispose() async {
    await database.close();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

Future<_BackupHarness> _createHarness({
  Future<void> Function()? afterRestore,
}) async {
  LoggerUtils.configure(enableVerbose: false);
  sqfliteFfiInit();
  final directory = await Directory.systemTemp.createTemp('zodiac_backup_test');
  final database = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: p.join(directory.path, 'backup.db'),
  );
  final fileStorage = FileStorageService(root: directory);
  final recordDao = BackupRecordDao(database.db);
  final service = BusinessBackupService(
    database: database.db,
    fileStorage: fileStorage,
    encryptionService: EncryptionService(),
    recordDao: recordDao,
    afterRestore: afterRestore ?? () async {},
  );
  return _BackupHarness(
    directory: directory,
    database: database,
    fileStorage: fileStorage,
    service: service,
    recordDao: recordDao,
  );
}

void main() {
  late _BackupHarness harness;

  setUp(() async {
    harness = await _createHarness();
  });

  tearDown(() async {
    await harness.dispose();
  });

  Future<void> seedTask() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final db = harness.database.db;
    await db.insert('tasks', <String, Object?>{
      'id': 'task-1',
      'title': '服务器巡检',
      'category_id': 'other',
      'repeat_type': 'none',
      'initial_reminder_at': now + 3600000,
      'timezone': 'Asia/Shanghai',
      'task_chain_id': 'task-1',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-1',
      'task_id': 'task-1',
      'title_snapshot': '服务器巡检',
      'category_id': 'other',
      'category_name_snapshot': '其他',
      'scheduled_at': now + 3600000,
      'reminder_at': now + 3600000,
      'status': 'pending',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('assets', <String, Object?>{
      'id': 'asset-1',
      'name': '测试服务器',
      'asset_type': 'cloud_server',
      'account_key': '',
      'identity_key': 'aliyun|root|cn-hangzhou|i-123',
      'attributes_json': '{}',
      'source': 'manual',
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> seedKnowledgeDoc({String id = 'doc-1'}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await harness.database.db.insert('knowledge_documents', <String, Object?>{
      'id': id,
      'category_id': 'linux',
      'title': '服务器巡检手册',
      'content': '每月对服务器做一次巡检，检查磁盘与证书。',
      'document_type': 'note',
      'revision': 1,
      'source_type': 'manual',
      'created_at': now,
      'updated_at': now,
    });
  }

  /// 手写一份可完全控制的备份文件。
  Future<File> writeBackup({
    required Map<String, Object?> tables,
    List<Map<String, Object?>> attachments = const <Map<String, Object?>>[],
    int? schemaVersion,
    int formatVersion = 1,
    Map<String, Object?> extraItemCount = const <String, Object?>{},
    bool fixItemCount = true,
  }) async {
    final counts = <String, Object?>{
      for (final entry in tables.entries)
        if (entry.value is List) entry.key: (entry.value as List).length,
      if (attachments.isNotEmpty) 'knowledge_attachments': attachments.length,
      ...extraItemCount,
    };
    final totalItems = counts.values.whereType<num>().fold<int>(
      0,
      (sum, value) => sum + value.toInt(),
    );
    final createdAt = DateTime.now();
    final aad = utf8.encode(
      'ops_backup|$formatVersion|business_data|${AppConstants.appVersion}|'
      '${DateTimeUtils.toUtcMs(createdAt)}|$totalItems',
    );
    final encodedTables = <String, Object?>{
      for (final entry in tables.entries)
        entry.key: fixItemCount
            ? entry.value
            : <String, Object?>{'broken': entry.value},
    };
    final payload = utf8.encode(
      jsonEncode(<String, Object?>{
        'database_schema_version':
            schemaVersion ?? AppConstants.databaseVersion,
        'tables': encodedTables,
        'attachment_files': attachments,
      }),
    );
    final encrypted = EncryptionService().encrypt(
      plaintext: payload,
      password: _password,
      aad: aad,
    );
    final document = <String, Object?>{
      'format': 'ops_backup',
      'format_version': formatVersion,
      'backup_type': 'business_data',
      'app_version': AppConstants.appVersion,
      'created_at': DateTimeUtils.toUtcMs(createdAt),
      'database_schema_version': schemaVersion ?? AppConstants.databaseVersion,
      'item_count': counts,
      'encryption': encrypted.header.toJson(),
      'ciphertext': encrypted.ciphertextBase64,
      'authentication_tag': encrypted.tagBase64,
    };
    final file = File(
      p.join(
        harness.directory.path,
        'generated_${DateTime.now().microsecondsSinceEpoch}.opsbak',
      ),
    );
    await file.writeAsString(jsonEncode(document));
    return file;
  }

  group('完整备份与合并恢复', () {
    test('任务、资产、知识文档与常用分类完整恢复，数量准确', () async {
      await seedTask();
      await seedKnowledgeDoc();
      final now = DateTime.now().millisecondsSinceEpoch;
      await harness.database.db.insert(
        'knowledge_category_favorites',
        <String, Object?>{
          'category_id': 'linux',
          'sort_order': 0,
          'created_at': now,
          'updated_at': now,
        },
      );

      final file = await harness.service.export(password: _password);
      final target = await _createHarness();
      addTearDown(() async => target.dispose());
      final result = await target.service.restore(
        file: file,
        password: _password,
      );

      expect(result.status, 'success');
      expect(result.importedTotal, greaterThan(0));
      expect(result.failedTotal, 0);
      expect(result.notificationsSynced, isTrue);

      // 实际数量与内容。
      expect(
        (await target.database.db.query('tasks')).length,
        result.imported['tasks'],
      );
      expect((await target.database.db.query('tasks')).length, 1);
      expect(
        (await target.database.db.query(
          'task_instances',
        )).first['title_snapshot'],
        '服务器巡检',
      );
      expect(
        (await target.database.db.query('assets')).first['identity_key'],
        'aliyun|root|cn-hangzhou|i-123',
      );
      expect(
        (await target.database.db.query('knowledge_documents')).first['title'],
        '服务器巡检手册',
      );
      // 常用分类：v6 遗漏的真实缺陷。
      expect(
        (await target.database.db.query('knowledge_category_favorites')).length,
        1,
      );

      final record = (await target.service.records()).first;
      expect(record.status, 'success');
      expect(record.notificationStatus, 'synced');
      expect(record.resultJson, contains('fts_rebuilt'));
    });

    test('恢复后重建全文索引，不依赖备份中的旧索引', () async {
      await seedKnowledgeDoc();
      final file = await harness.service.export(password: _password);
      final target = await _createHarness();
      addTearDown(() async => target.dispose());
      final result = await target.service.restore(
        file: file,
        password: _password,
      );
      if (!KnowledgeFts.supported) {
        expect(result.ftsRebuilt, isFalse);
        return;
      }
      expect(result.ftsRebuilt, isTrue);
      final rows = await target.database.db.rawQuery(
        'SELECT COUNT(*) AS c FROM knowledge_search_fts',
      );
      expect(rows.first['c'], 1);
    });

    test('主键重复时跳过已存在记录，不重复插入', () async {
      await seedTask();
      final file = await harness.service.export(password: _password);

      final first = await harness.service.restore(
        file: file,
        password: _password,
      );
      // 同一个库恢复自己：全部记录都已存在。
      expect(first.importedTotal, 0);
      expect(first.skippedTotal, greaterThan(0));
      expect((await harness.database.db.query('tasks')).length, 1);
      expect((await harness.database.db.query('assets')).length, 1);
    });

    test('通知同步失败单独记录，业务数据仍判定为已恢复', () async {
      await seedTask();
      final file = await harness.service.export(password: _password);

      final target = await _createHarness(
        afterRestore: () async => throw StateError('模拟通知同步失败'),
      );
      addTearDown(() async => target.dispose());
      final result = await target.service.restore(
        file: file,
        password: _password,
      );

      expect(result.status, 'partial_success');
      expect(result.notificationsSynced, isFalse);
      expect(result.warnings, isNotEmpty);
      expect((await target.database.db.query('tasks')).length, 1);
      final record = (await target.service.records()).first;
      expect(record.status, 'partial_success');
      expect(record.notificationStatus, 'failed');
      expect(record.notificationError, isNotNull);
    });

    test('恢复后未执行的 AI 操作计划被标记为过期', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await harness.database.db.insert('ai_task_operations', <String, Object?>{
        'id': 'op-1',
        'operation_type': 'createTask',
        'request_payload': '{}',
        'status': 'pending_confirmation',
        'created_at': now,
        'expires_at': now + 1800000,
      });
      final file = await harness.service.export(password: _password);

      final target = await _createHarness();
      addTearDown(() async => target.dispose());
      await target.service.restore(file: file, password: _password);
      final rows = await target.database.db.query('ai_task_operations');
      expect(rows.length, 1);
      expect(rows.first['status'], 'expired');
    });
  });

  group('预检查与原子性', () {
    test('备份来自更高版本数据库时拒绝恢复', () async {
      final file = await writeBackup(
        tables: const <String, Object?>{},
        schemaVersion: AppConstants.databaseVersion + 1,
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('更高版本'),
          ),
        ),
      );
      expect((await harness.service.records()).first.status, 'failed');
    });

    test('未知数据表被拒绝，不写入任何数据', () async {
      final file = await writeBackup(
        tables: <String, Object?>{
          'future_table': <Object?>[
            <String, Object?>{'id': 'x'},
          ],
        },
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('无法识别的数据表'),
          ),
        ),
      );
      expect((await harness.service.records()).first.status, 'failed');
    });

    test('非法字段在预检查阶段被拒绝', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final file = await writeBackup(
        tables: <String, Object?>{
          'tasks': <Object?>[
            <String, Object?>{
              'id': 'task-x',
              'title': '带非法字段',
              'category_id': 'other',
              'repeat_type': 'none',
              'initial_reminder_at': now + 1000,
              'timezone': 'Asia/Shanghai',
              'created_at': now,
              'updated_at': now,
              'unknown_column': 'x',
            },
          ],
        },
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('不存在的字段'),
          ),
        ),
      );
      expect((await harness.database.db.query('tasks')).length, 0);
    });

    test('唯一约束冲突整体回滚，不留半份数据', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      Map<String, Object?> asset(String id) => <String, Object?>{
        'id': id,
        'name': '同名服务器',
        'asset_type': 'cloud_server',
        'account_key': '',
        'identity_key': 'aliyun|root|cn-hangzhou|i-same',
        'attributes_json': '{}',
        'source': 'manual',
        'status': 'active',
        'created_at': now,
        'updated_at': now,
      };
      final file = await writeBackup(
        tables: <String, Object?>{
          'assets': <Object?>[asset('asset-a'), asset('asset-b')],
        },
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('唯一约束冲突'),
          ),
        ),
      );
      expect((await harness.database.db.query('assets')).length, 0);
      expect((await harness.service.records()).first.status, 'failed');
    });

    test('外键失败整体回滚', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final file = await writeBackup(
        tables: <String, Object?>{
          'task_instances': <Object?>[
            <String, Object?>{
              'id': 'instance-orphan',
              'task_id': 'missing-task',
              'title_snapshot': '孤儿记录',
              'category_id': 'other',
              'scheduled_at': now,
              'reminder_at': now,
              'status': 'pending',
              'created_at': now,
              'updated_at': now,
            },
          ],
        },
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('外键约束失败'),
          ),
        ),
      );
      expect((await harness.database.db.query('task_instances')).length, 0);
      expect((await harness.service.records()).first.status, 'failed');
    });
  });

  group('附件一致性', () {
    Map<String, Object?> attachmentOf(
      List<int> bytes, {
      String path = 'knowledge_files/aa/test.bin',
      String? sha256,
      int? size,
    }) {
      return <String, Object?>{
        'storage_path': path,
        'bytes_base64': base64Encode(bytes),
        'size': size ?? bytes.length,
        'sha256': sha256 ?? HashUtils.sha256Hex(bytes),
      };
    }

    test('附件 SHA256 不符时在写库前拒绝', () async {
      final file = await writeBackup(
        tables: const <String, Object?>{},
        attachments: <Map<String, Object?>>[
          attachmentOf(<int>[1, 2, 3, 4], sha256: 'deadbeef' * 8),
        ],
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('SHA256'),
          ),
        ),
      );
      expect((await harness.service.records()).first.status, 'failed');
    });

    test('附件路径不合法时拒绝恢复', () async {
      final file = await writeBackup(
        tables: const <String, Object?>{},
        attachments: <Map<String, Object?>>[
          attachmentOf(<int>[1, 2, 3], path: '../escape.bin'),
        ],
      );
      await expectLater(
        harness.service.restore(file: file, password: _password),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            contains('路径不合法'),
          ),
        ),
      );
    });

    test('附件正常恢复并校验落盘内容', () async {
      final bytes = utf8.encode('attachment-content');
      final file = await writeBackup(
        tables: const <String, Object?>{},
        attachments: <Map<String, Object?>>[attachmentOf(bytes)],
      );
      final result = await harness.service.restore(
        file: file,
        password: _password,
      );
      expect(result.restoredFiles, 1);
      expect(result.failedFiles, 0);
      final restored = await harness.fileStorage.readBytes(
        'knowledge_files/aa/test.bin',
      );
      expect(restored, isNotNull);
      expect(utf8.decode(restored!), 'attachment-content');
    });

    test('附件已存在且内容不同：保留本地文件并记为冲突，不算跳过成功', () async {
      final bytes = utf8.encode('old');
      final existing = await harness.fileStorage.resolve(
        'knowledge_files/aa/test.bin',
      );
      await existing.parent.create(recursive: true);
      await existing.writeAsBytes(bytes, flush: true);
      final file = await writeBackup(
        tables: const <String, Object?>{},
        attachments: <Map<String, Object?>>[
          attachmentOf(utf8.encode('new-content')),
        ],
      );
      final result = await harness.service.restore(
        file: file,
        password: _password,
      );
      // F03：内容不同说明是用户原文件，既不能覆盖，也不能算「已恢复」。
      expect(result.conflictFiles, 1);
      expect(result.skippedFiles, 0);
      expect(result.restoredFiles, 0);
      final current = await harness.fileStorage.readBytes(
        'knowledge_files/aa/test.bin',
      );
      expect(utf8.decode(current!), 'old');
    });

    test('附件写入失败时数据仍恢复，但状态为部分成功', () async {
      // 用同名文件占住目录位置，使附件目录无法创建。
      final root = await harness.fileStorage.rootDirectory();
      final blocker = File(p.join(root.path, 'knowledge_files'));
      await blocker.parent.create(recursive: true);
      await blocker.writeAsString('blocker');

      final now = DateTime.now().millisecondsSinceEpoch;
      final file = await writeBackup(
        tables: <String, Object?>{
          'tasks': <Object?>[
            <String, Object?>{
              'id': 'task-att',
              'title': '附件失败但任务要成功',
              'category_id': 'other',
              'repeat_type': 'none',
              'initial_reminder_at': now + 1000,
              'timezone': 'Asia/Shanghai',
              'created_at': now,
              'updated_at': now,
            },
          ],
        },
        attachments: <Map<String, Object?>>[attachmentOf(utf8.encode('data'))],
      );
      final result = await harness.service.restore(
        file: file,
        password: _password,
      );
      expect(result.status, 'partial_success');
      expect(result.failedFiles, 1);
      expect(result.warnings, isNotEmpty);
      expect((await harness.database.db.query('tasks')).length, 1);
      final record = (await harness.service.records()).first;
      expect(record.status, 'partial_success');
    });
  });

  group('备份策略完整性', () {
    test('所有业务表都已在备份清单中且真实存在', () async {
      final tables = await harness.database.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final existing = tables
          .map((row) => row['name'] as String)
          .where(
            (name) =>
                !name.startsWith('sqlite_') &&
                !name.startsWith('knowledge_search_fts'),
          )
          .toSet();

      // 清单里的表必须真实存在（防止拼写错误导致「静默跳过」）。
      for (final table in BusinessBackupPolicy.businessTables) {
        expect(existing, contains(table), reason: '备份清单中的表 $table 不存在于数据库');
      }

      // 数据库里的每张表都必须被显式归类。
      final classified = <String>{
        ...BusinessBackupPolicy.allKnownTables,
        ...BusinessBackupPolicy.transientTables,
      };
      expect(
        existing.difference(classified),
        isEmpty,
        reason: '存在未归类的新表，必须在 BusinessBackupPolicy 中明确备份策略',
      );

      // 敏感表不得出现在普通业务备份清单中。
      expect(
        BusinessBackupPolicy.businessTables.where(
          BusinessBackupPolicy.mfaTables.contains,
        ),
        isEmpty,
      );
    });
  });
}
