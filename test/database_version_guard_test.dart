import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/constants/app_constants.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/core/utils/logger_utils.dart';

/// V3.3.1 数据库版本防护回归测试。
///
/// 覆盖两条不可回退的底线：
/// 1. 降级不得删除数据库（旧实现的 `onDatabaseDowngradeDelete` 会直接删库）；
/// 2. 缺少迁移脚本不得静默跳过（旧实现的 `continue` 会错误提升 user_version）。
void main() {
  late Directory tempDir;
  late String dbPath;

  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zodiac_version_guard');
    dbPath = p.join(tempDir.path, 'zodiac_ops.db');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  /// 写入任务、资产与知识库三类代表性数据。
  Future<void> seedBusinessData(AppDatabase app) async {
    final db = app.db;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('tasks', <String, Object?>{
      'id': 'task-guard',
      'title': '数据库版本保护测试任务',
      'category_id': 'other',
      'repeat_type': 'none',
      'initial_reminder_at': now + 3600000,
      'timezone': 'Asia/Shanghai',
      'task_chain_id': 'task-guard',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-guard',
      'task_id': 'task-guard',
      'title_snapshot': '数据库版本保护测试任务',
      'category_id': 'other',
      'category_name_snapshot': '其他',
      'scheduled_at': now + 3600000,
      'reminder_at': now + 3600000,
      'status': 'pending',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('assets', <String, Object?>{
      'id': 'asset-guard',
      'name': '版本保护测试资产',
      'asset_type': 'cloud_server',
      'account_key': '',
      'attributes_json': '{}',
      'source': 'manual',
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('knowledge_documents', <String, Object?>{
      'id': 'doc-guard',
      'category_id': 'linux',
      'title': '版本保护测试文档',
      'content': '正文内容',
      'document_type': 'note',
      'revision': 1,
      'source_type': 'manual',
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> expectBusinessDataIntact(AppDatabase app) async {
    final db = app.db;
    expect((await db.query('tasks')).length, 1);
    expect((await db.query('task_instances')).length, 1);
    expect((await db.query('assets')).length, 1);
    expect((await db.query('knowledge_documents')).length, 1);
    expect((await db.query('tasks')).first['title'], '数据库版本保护测试任务');
    expect((await db.query('knowledge_documents')).first['title'], '版本保护测试文档');
  }

  group('降级保护', () {
    test('数据库版本高于应用版本时拒绝打开，且不删除任何数据', () async {
      final higherVersion = AppDatabase.schemaVersion + 1;
      final future = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
        version: higherVersion,
      );
      await seedBusinessData(future);
      expect(await future.db.getVersion(), higherVersion);
      await future.close();

      // 用当前（较低）版本代码打开：必须失败。
      await expectLater(
        AppDatabase.open(factory: databaseFactoryFfi, path: dbPath),
        throwsA(
          isA<DatabaseVersionException>()
              .having(
                (error) => error.reason,
                'reason',
                DatabaseVersionReason.downgrade,
              )
              .having(
                (error) => error.fileVersion,
                'fileVersion',
                higherVersion,
              )
              .having(
                (error) => error.codeVersion,
                'codeVersion',
                AppDatabase.schemaVersion,
              )
              .having(
                (error) => error.message,
                'message',
                contains('高于当前应用版本'),
              ),
        ),
      );

      // 文件仍在，且版本号没有被覆盖。
      expect(File(dbPath).existsSync(), isTrue);
      final raw = await databaseFactoryFfi.openDatabase(dbPath);
      expect(await raw.getVersion(), higherVersion);
      await raw.close();

      // 升级回正确版本后，原始数据与表结构完整。
      final reopened = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
        version: higherVersion,
      );
      await expectBusinessDataIntact(reopened);
      final tables = await reopened.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      final names = tables.map((row) => row['name'] as String).toSet();
      expect(
        names,
        containsAll(<String>[
          'tasks',
          'task_instances',
          'assets',
          'knowledge_documents',
          'mfa_accounts',
          'backup_records',
        ]),
      );
      await reopened.close();
    });
  });

  group('迁移脚本缺失防护', () {
    test('缺少迁移脚本时立即失败，不提升版本号、不丢数据', () async {
      final current = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      await seedBusinessData(current);
      expect(await current.db.getVersion(), AppDatabase.schemaVersion);
      await current.close();

      // 请求升级到没有脚本的版本：必须显式失败。
      await expectLater(
        AppDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
          version: AppDatabase.schemaVersion + 1,
        ),
        throwsA(
          isA<DatabaseVersionException>().having(
            (error) => error.reason,
            'reason',
            DatabaseVersionReason.missingMigration,
          ),
        ),
      );

      // 版本号未被错误提升，数据完整。
      final reopened = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      expect(await reopened.db.getVersion(), AppDatabase.schemaVersion);
      await expectBusinessDataIntact(reopened);
      await reopened.close();
    });
  });

  group('全新安装与升级安装结构一致', () {
    test('v3 升级到最新版本：历史数据完整，结构补齐', () async {
      // 先用真实迁移脚本构造一个 v3 数据库（v1 -> v2 -> v3）。
      await _createLegacyV1Database(dbPath);
      final v3 = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
        version: 3,
      );
      expect(await v3.db.getVersion(), 3);
      final now = DateTime.now().millisecondsSinceEpoch;
      await v3.db.insert('tasks', <String, Object?>{
        'id': 'task-v3',
        'title': 'V3 历史任务',
        'category_id': 'other',
        'repeat_type': 'none',
        'initial_reminder_at': now + 3600000,
        'timezone': 'Asia/Shanghai',
        'task_chain_id': 'task-v3',
        'created_at': now,
        'updated_at': now,
      });
      await v3.db.insert('task_instances', <String, Object?>{
        'id': 'instance-v3',
        'task_id': 'task-v3',
        'title_snapshot': 'V3 历史任务',
        'category_id': 'other',
        'category_name_snapshot': '其他',
        'scheduled_at': now + 3600000,
        'reminder_at': now + 3600000,
        'status': 'pending',
        'notification_state': 'none',
        'created_at': now,
        'updated_at': now,
      });
      await v3.close();

      final upgraded = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      expect(await upgraded.db.getVersion(), AppDatabase.schemaVersion);
      expect((await upgraded.db.query('tasks')).length, 1);
      expect((await upgraded.db.query('task_instances')).length, 1);
      expect(
        (await upgraded.db.query(
          'task_instances',
        )).first['notification_status'],
        'pending',
      );
      final tables = (await upgraded.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )).map((row) => row['name'] as String).toSet();
      expect(
        tables,
        containsAll(<String>['assets', 'mfa_accounts', 'knowledge_documents']),
      );
      await upgraded.close();
    });

    test('v6 升级到 v7：备份记录支持部分成功且保留历史记录', () async {
      await _createLegacyV1Database(dbPath);
      final v6 = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
        version: 6,
      );
      expect(await v6.db.getVersion(), 6);
      final now = DateTime.now().millisecondsSinceEpoch;
      await v6.db.insert('backup_records', <String, Object?>{
        'id': 'record-v6',
        'operation_type': 'export',
        'backup_type': 'business_data',
        'backup_format_version': 1,
        'database_schema_version': 6,
        'app_version': '3.3.0',
        'file_name': 'old.opsbak',
        'item_count_json': '{"tasks": 3}',
        'status': 'success',
        'started_at': now,
        'completed_at': now,
      });
      await v6.close();

      final upgraded = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      expect(await upgraded.db.getVersion(), AppDatabase.schemaVersion);
      final columns = await upgraded.db.rawQuery(
        'PRAGMA table_info(backup_records)',
      );
      final names = columns.map((row) => row['name'] as String).toSet();
      expect(
        names,
        containsAll(<String>['notification_status', 'result_json']),
      );

      final rows = await upgraded.db.query('backup_records');
      expect(rows.length, 1);
      expect(rows.first['file_name'], 'old.opsbak');
      expect(rows.first['status'], 'success');
      expect(rows.first['notification_status'], 'pending');

      // 新状态与通知字段可写入（旧 CHECK 约束会拒绝 partial_success）。
      await upgraded.db.update(
        'backup_records',
        <String, Object?>{
          'status': 'partial_success',
          'notification_status': 'failed',
          'result_json': '{"warnings":["附件 1 个失败"]}',
        },
        where: 'id = ?',
        whereArgs: <Object?>['record-v6'],
      );
      final updated = await upgraded.db.query('backup_records');
      expect(updated.first['status'], 'partial_success');
      expect(updated.first['notification_status'], 'failed');
      await upgraded.close();
    });

    test('v1 升级库与全新库的表、列、索引结构一致', () async {
      final freshPath = p.join(tempDir.path, 'fresh.db');
      final fresh = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: freshPath,
      );
      final freshSchema = await _dumpSchema(fresh.db);
      await fresh.close();

      final upgradePath = p.join(tempDir.path, 'upgrade.db');
      await _createLegacyV1Database(upgradePath);
      final upgraded = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: upgradePath,
      );
      final upgradedSchema = await _dumpSchema(upgraded.db);
      await upgraded.close();

      expect(
        upgradedSchema.keys.toSet(),
        freshSchema.keys.toSet(),
        reason: '升级库与全新库的表集合应一致',
      );
      for (final table in freshSchema.keys) {
        expect(
          upgradedSchema[table],
          freshSchema[table],
          reason: '表 $table 的列定义应一致（名称/类型/NOT NULL/默认值/主键）',
        );
      }
      expect(upgradedSchema['__indexes__'], freshSchema['__indexes__']);
    });
  });
}

/// 导出结构快照：表 -> 列定义；`__indexes__` -> 索引定义。
Future<Map<String, Object?>> _dumpSchema(Database db) async {
  final result = <String, Object?>{};
  final tables = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table' "
    "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '%_fts_%' "
    "AND name != 'knowledge_search_fts' ORDER BY name",
  );
  for (final row in tables) {
    final table = row['name'] as String;
    final columns = await db.rawQuery('PRAGMA table_info("$table")');
    result[table] =
        columns
            .map(
              (column) =>
                  '${column['name']}|${column['type']}|notnull=${column['notnull']}'
                  '|default=${column['dflt_value']}|pk=${column['pk']}',
            )
            .toList(growable: false)
          ..sort();
  }
  final indexes = await db.rawQuery(
    "SELECT name, sql FROM sqlite_master WHERE type='index' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );
  result['__indexes__'] = indexes
      .map((row) => '${row['name']}')
      .toList(growable: false);
  return result;
}

/// 复刻历史 v1 结构（与 V1.0 一致），用于升级路径对比。
Future<void> _createLegacyV1Database(String path) async {
  const schema = <String>[
    '''
    CREATE TABLE tasks (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT,
      repeat_type TEXT NOT NULL,
      repeat_rule TEXT,
      initial_reminder_at INTEGER NOT NULL,
      timezone TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      deleted_at INTEGER
    )
    ''',
    'CREATE INDEX idx_tasks_active ON tasks(is_active, deleted_at)',
    '''
    CREATE TABLE task_instances (
      id TEXT PRIMARY KEY,
      task_id TEXT NOT NULL,
      title_snapshot TEXT NOT NULL,
      description_snapshot TEXT,
      scheduled_at INTEGER NOT NULL,
      reminder_at INTEGER NOT NULL,
      status TEXT NOT NULL,
      notification_id INTEGER,
      notification_state TEXT NOT NULL DEFAULT 'none',
      snooze_count INTEGER NOT NULL DEFAULT 0,
      completed_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
    )
    ''',
    'CREATE UNIQUE INDEX idx_instances_task_scheduled '
        'ON task_instances(task_id, scheduled_at)',
    'CREATE INDEX idx_instances_status ON task_instances(status)',
    'CREATE INDEX idx_instances_reminder ON task_instances(reminder_at)',
    'CREATE INDEX idx_instances_task ON task_instances(task_id)',
    'CREATE INDEX idx_instances_completed ON task_instances(completed_at)',
    '''
    CREATE TABLE task_action_logs (
      id TEXT PRIMARY KEY,
      task_instance_id TEXT NOT NULL,
      action_type TEXT NOT NULL,
      old_value TEXT,
      new_value TEXT,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (task_instance_id) REFERENCES task_instances(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX idx_logs_instance ON task_action_logs(task_instance_id, created_at)',
    '''
    CREATE TABLE chat_sessions (
      id TEXT PRIMARY KEY,
      title TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_sessions_updated ON chat_sessions(updated_at)',
    '''
    CREATE TABLE chat_messages (
      id TEXT PRIMARY KEY,
      session_id TEXT NOT NULL,
      role TEXT NOT NULL,
      content TEXT NOT NULL,
      model TEXT,
      status TEXT,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (session_id) REFERENCES chat_sessions(id) ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX idx_messages_session ON chat_messages(session_id, created_at)',
  ];
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final statement in schema) {
          batch.execute(statement);
        }
        await batch.commit(noResult: true);
      },
    ),
  );
  await db.close();
  expect(AppConstants.databaseVersion, greaterThan(1));
}
