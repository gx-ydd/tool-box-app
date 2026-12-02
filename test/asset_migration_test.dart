import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/utils/logger_utils.dart';

/// v2 数据库结构（迁移前状态，字段与 V2.0 迁移脚本产出一致）。
const List<String> _v2Schema = <String>[
  '''
  CREATE TABLE task_categories (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT,
    icon TEXT NOT NULL DEFAULT 'other',
    color INTEGER NOT NULL DEFAULT 4284696920,
    default_reminder_value INTEGER,
    default_reminder_unit TEXT NOT NULL DEFAULT 'none',
    default_reminder_hour INTEGER NOT NULL DEFAULT 9,
    default_reminder_minute INTEGER NOT NULL DEFAULT 0,
    advance_reminder_days INTEGER,
    sort_order INTEGER NOT NULL DEFAULT 0,
    is_system INTEGER NOT NULL DEFAULT 0,
    is_enabled INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE tasks (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT,
    category_id TEXT NOT NULL DEFAULT 'other',
    repeat_type TEXT NOT NULL,
    repeat_rule TEXT,
    initial_reminder_at INTEGER NOT NULL,
    timezone TEXT NOT NULL,
    expires_at INTEGER,
    advance_reminder_days INTEGER,
    source_task_id TEXT,
    source_task_instance_id TEXT,
    task_chain_id TEXT,
    generation_index INTEGER NOT NULL DEFAULT 0,
    is_active INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
  )
  ''',
  '''
  CREATE TABLE task_instances (
    id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL,
    title_snapshot TEXT NOT NULL,
    description_snapshot TEXT,
    category_id TEXT NOT NULL DEFAULT 'other',
    category_name_snapshot TEXT,
    scheduled_at INTEGER NOT NULL,
    reminder_at INTEGER NOT NULL,
    expires_at INTEGER,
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
  '''
  CREATE TABLE ai_task_operations (
    id TEXT PRIMARY KEY,
    session_id TEXT,
    message_id TEXT,
    operation_type TEXT NOT NULL,
    request_payload TEXT NOT NULL,
    result_payload TEXT,
    status TEXT NOT NULL,
    target_task_id TEXT,
    target_task_instance_id TEXT,
    error_message TEXT,
    created_at INTEGER NOT NULL,
    confirmed_at INTEGER,
    executed_at INTEGER,
    expires_at INTEGER NOT NULL
  )
  ''',
];

void main() {
  late Directory tempDir;
  late String dbPath;

  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zodiac_asset_migration_');
    dbPath = p.join(tempDir.path, 'zodiac_ops.db');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> createV2Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final statement in _v2Schema) {
            batch.execute(statement);
          }
          await batch.commit(noResult: true);
        },
      ),
    );

    final now = DateTime.utc(2026, 12, 1, 1, 0);
    await db.insert('task_categories', <String, Object?>{
      'id': 'other',
      'name': '其他',
      'icon': 'other',
      'color': 4284696920,
      'default_reminder_unit': 'none',
      'default_reminder_hour': 9,
      'default_reminder_minute': 0,
      'sort_order': 10,
      'is_system': 1,
      'is_enabled': 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('tasks', <String, Object?>{
      'id': 'task-v2',
      'title': 'V2 巡检任务',
      'category_id': 'server_inspection',
      'repeat_type': 'weekly',
      'repeat_rule': '{"weekday":1}',
      'initial_reminder_at': now.millisecondsSinceEpoch,
      'timezone': 'Asia/Shanghai',
      'generation_index': 0,
      'is_active': 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
      'task_chain_id': 'task-v2',
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-v2',
      'task_id': 'task-v2',
      'title_snapshot': 'V2 巡检任务',
      'category_id': 'server_inspection',
      'category_name_snapshot': '服务器巡检',
      'scheduled_at': now.millisecondsSinceEpoch,
      'reminder_at': now.millisecondsSinceEpoch,
      'status': 'snoozed',
      'snooze_count': 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.close();
  }

  test('v2 升级到最新版本：新增资产表与通知状态，历史任务保持不变', () async {
    await createV2Database();

    final app = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final db = app.db;

    expect(await db.getVersion(), AppDatabase.schemaVersion);

    for (final table in <String>[
      'assets',
      'asset_import_batches',
      'asset_task_links',
    ]) {
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        <Object?>[table],
      );
      expect(rows, isNotEmpty, reason: '缺少表 $table');
    }

    // 历史任务与执行记录不受影响。
    final tasks = await db.query('tasks');
    expect(tasks, hasLength(1));
    expect(tasks.single['title'], 'V2 巡检任务');
    expect(tasks.single['repeat_rule'], '{"weekday":1}');

    final instances = await db.query('task_instances');
    expect(instances, hasLength(1));
    expect(instances.single['status'], 'snoozed');
    expect(instances.single['snooze_count'], 1);
    // v4：通知状态列已补齐，历史 'none' 回填为 pending。
    expect(instances.single['notification_status'], 'pending');
    expect(instances.single['notification_retry_count'], 0);

    // 新表可用：写入资产并验证外部 ID 唯一约束。
    final now = DateTime.utc(2026, 12, 2).millisecondsSinceEpoch;
    await db.insert('assets', <String, Object?>{
      'id': 'asset-1',
      'name': 'prod-web-01',
      'asset_type': 'cloud_server',
      'provider': 'aliyun',
      'external_id': 'i-bp1abc001',
      'identity_key': 'aliyun|||i-bp1abc001',
      'created_at': now,
      'updated_at': now,
    });

    await expectLater(
      db.insert('assets', <String, Object?>{
        'id': 'asset-2',
        'name': '重复实例',
        'asset_type': 'cloud_server',
        'identity_key': 'aliyun|||i-bp1abc001',
        'created_at': now,
        'updated_at': now,
      }),
      throwsA(isA<DatabaseException>()),
    );

    // 重启不重复迁移，资产数据保留。
    await app.close();
    final reopened = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    expect((await reopened.db.query('assets')).length, 1);
    expect(await reopened.db.getVersion(), AppDatabase.schemaVersion);
    await reopened.close();
  });
}
