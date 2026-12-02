import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/utils/logger_utils.dart';

/// v1.0 真实表结构（用于迁移测试，保持与历史版本一致）。
const List<String> _v1Schema = <String>[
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
  'CREATE UNIQUE INDEX idx_instances_task_scheduled ON task_instances(task_id, scheduled_at)',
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

void main() {
  late Directory tempDir;
  late String dbPath;

  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zodiac_migration_');
    dbPath = p.join(tempDir.path, 'zodiac_ops.db');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> createV1Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final statement in _v1Schema) {
            batch.execute(statement);
          }
          await batch.commit(noResult: true);
        },
      ),
    );

    final now = DateTime.utc(2026, 12, 1, 1, 0);
    final reminderAt = DateTime.utc(2026, 12, 5, 1, 0);
    await db.insert('tasks', <String, Object?>{
      'id': 'task-v1',
      'title': 'V1 巡检任务',
      'description': '历史任务',
      'repeat_type': 'weekly',
      'repeat_rule': '{"weekday":1}',
      'initial_reminder_at': reminderAt.millisecondsSinceEpoch,
      'timezone': 'Asia/Shanghai',
      'is_active': 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('tasks', <String, Object?>{
      'id': 'task-v1-single',
      'title': 'V1 单次任务',
      'repeat_type': 'none',
      'initial_reminder_at': reminderAt.millisecondsSinceEpoch,
      'timezone': 'Asia/Shanghai',
      'is_active': 1,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-v1',
      'task_id': 'task-v1',
      'title_snapshot': 'V1 巡检任务',
      'description_snapshot': '历史任务',
      'scheduled_at': reminderAt.millisecondsSinceEpoch,
      'reminder_at': reminderAt.millisecondsSinceEpoch,
      'status': 'snoozed',
      'notification_id': 1024,
      'notification_state': 'scheduled',
      'snooze_count': 2,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-v1-done',
      'task_id': 'task-v1-single',
      'title_snapshot': 'V1 单次任务',
      'scheduled_at': now.millisecondsSinceEpoch - 86400000,
      'reminder_at': now.millisecondsSinceEpoch - 86400000,
      'status': 'completed',
      'completed_at': now.millisecondsSinceEpoch,
      'snooze_count': 0,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('task_action_logs', <String, Object?>{
      'id': 'log-v1',
      'task_instance_id': 'instance-v1',
      'action_type': 'snoozed',
      'old_value': '旧时间',
      'new_value': '新时间',
      'created_at': now.millisecondsSinceEpoch,
    });
    await db.insert('chat_sessions', <String, Object?>{
      'id': 'session-v1',
      'title': '历史会话',
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
    });
    await db.insert('chat_messages', <String, Object?>{
      'id': 'message-v1',
      'session_id': 'session-v1',
      'role': 'user',
      'content': '今天有哪些任务',
      'created_at': now.millisecondsSinceEpoch,
    });

    await db.close();
  }

  test('v1 数据库升级后保留历史数据并补齐分类字段', () async {
    await createV1Database();

    final app = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final db = app.db;

    // 表结构升级。
    expect(await db.getVersion(), AppDatabase.schemaVersion);
    final taskColumns = await db.rawQuery('PRAGMA table_info(tasks)');
    final taskColumnNames = taskColumns
        .map((row) => row['name'] as String)
        .toSet();
    expect(
      taskColumnNames,
      containsAll(<String>[
        'category_id',
        'expires_at',
        'advance_reminder_days',
        'source_task_id',
        'source_task_instance_id',
        'task_chain_id',
        'generation_index',
      ]),
    );
    final instanceColumns = await db.rawQuery(
      'PRAGMA table_info(task_instances)',
    );
    final instanceColumnNames = instanceColumns
        .map((row) => row['name'] as String)
        .toSet();
    expect(
      instanceColumnNames,
      containsAll(<String>[
        'category_id',
        'category_name_snapshot',
        'expires_at',
      ]),
    );
    expect(
      await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='ai_task_operations'",
      ),
      isNotEmpty,
    );

    // 历史数据完整保留。
    final tasks = await db.query('tasks', orderBy: 'id ASC');
    expect(tasks.length, 2);
    final recurring = tasks.firstWhere((row) => row['id'] == 'task-v1');
    expect(recurring['title'], 'V1 巡检任务');
    expect(recurring['repeat_type'], 'weekly');
    expect(recurring['repeat_rule'], '{"weekday":1}');
    expect(recurring['category_id'], 'other');
    expect(recurring['task_chain_id'], 'task-v1');
    expect(recurring['generation_index'], 0);

    final instances = await db.query('task_instances', orderBy: 'id ASC');
    expect(instances.length, 2);
    final snoozed = instances.firstWhere((row) => row['id'] == 'instance-v1');
    expect(snoozed['status'], 'snoozed');
    expect(snoozed['snooze_count'], 2);
    expect(snoozed['notification_id'], 1024);
    expect(snoozed['category_id'], 'other');
    expect(snoozed['category_name_snapshot'], '其他');
    final completed = instances.firstWhere(
      (row) => row['id'] == 'instance-v1-done',
    );
    expect(completed['status'], 'completed');
    expect(completed['completed_at'], isNotNull);

    // 聊天历史保留。
    expect((await db.query('chat_sessions')).length, 1);
    expect((await db.query('chat_messages')).length, 1);
    expect((await db.query('task_action_logs')).length, 1);

    // 内置分类写入且无重复。
    expect((await db.query('task_categories')).length, 19);

    await app.close();

    // 再次打开不应重复写入内置分类。
    final reopened = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    expect((await reopened.db.query('task_categories')).length, 19);
    await reopened.close();
  });
}
