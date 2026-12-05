import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/utils/logger_utils.dart';

/// v4 结构（V3.1.x）的关键表，用于验证 v4 -> v5 迁移。
const List<String> _v4Schema = <String>[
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
    notification_status TEXT NOT NULL DEFAULT 'pending',
    notification_scheduled_at INTEGER,
    notification_error TEXT,
    notification_retry_count INTEGER NOT NULL DEFAULT 0,
    notification_last_checked_at INTEGER,
    snooze_count INTEGER NOT NULL DEFAULT 0,
    completed_at INTEGER,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE
  )
  ''',
  '''
  CREATE TABLE task_action_logs (
    id TEXT PRIMARY KEY,
    task_instance_id TEXT NOT NULL,
    action_type TEXT NOT NULL,
    old_value TEXT,
    new_value TEXT,
    created_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE chat_sessions (
    id TEXT PRIMARY KEY,
    title TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE chat_messages (
    id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    role TEXT NOT NULL,
    content TEXT NOT NULL,
    model TEXT,
    status TEXT,
    created_at INTEGER NOT NULL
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
  '''
  CREATE TABLE assets (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    asset_type TEXT NOT NULL,
    provider TEXT,
    account_key TEXT NOT NULL DEFAULT '',
    external_id TEXT,
    region TEXT,
    public_ip TEXT,
    private_ip TEXT,
    billing_type TEXT,
    expires_at INTEGER,
    advance_reminder_days INTEGER NOT NULL DEFAULT 7,
    attributes_json TEXT NOT NULL DEFAULT '{}',
    identity_key TEXT,
    source TEXT NOT NULL DEFAULT 'manual',
    status TEXT NOT NULL DEFAULT 'active',
    last_import_id TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
  )
  ''',
];

void main() {
  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zodiac_v5_migration');
    dbPath = p.join(tempDir.path, 'zodiac_ops.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> createV4Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, version) async {
          final batch = db.batch();
          for (final statement in _v4Schema) {
            batch.execute(statement);
          }
          await batch.commit(noResult: true);
        },
      ),
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('task_categories', <String, Object?>{
      'id': 'other',
      'name': '其他',
      'icon': 'other',
      'color': 4284696920,
      'default_reminder_unit': 'none',
      'default_reminder_hour': 9,
      'default_reminder_minute': 0,
      'sort_order': 0,
      'is_system': 1,
      'is_enabled': 1,
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('tasks', <String, Object?>{
      'id': 'task-1',
      'title': '历史巡检任务',
      'category_id': 'other',
      'repeat_type': 'weekly',
      'initial_reminder_at': now,
      'timezone': 'Asia/Shanghai',
      'task_chain_id': 'task-1',
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('task_instances', <String, Object?>{
      'id': 'instance-1',
      'task_id': 'task-1',
      'title_snapshot': '历史巡检任务',
      'category_id': 'other',
      'category_name_snapshot': '其他',
      'scheduled_at': now,
      'reminder_at': now,
      'status': 'pending',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('assets', <String, Object?>{
      'id': 'asset-1',
      'name': '生产服务器',
      'asset_type': 'cloud_server',
      'account_key': '',
      'attributes_json': '{}',
      'source': 'manual',
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('chat_sessions', <String, Object?>{
      'id': 'session-1',
      'title': '历史会话',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('chat_messages', <String, Object?>{
      'id': 'message-1',
      'session_id': 'session-1',
      'role': 'user',
      'content': '今天有哪些任务？',
      'created_at': now,
    });
    await db.close();
  }

  test('v4 升级到最新版本：v5 与 v6 新表字段就绪，历史数据完整保留', () async {
    await createV4Database();

    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final db = database.db;

    // 版本：迁移始终升级到当前 schema 版本（v4 -> v5 -> v6）
    final version = await db.getVersion();
    expect(version, AppDatabase.schemaVersion);

    // 历史数据保留
    final tasks = await db.query('tasks');
    expect(tasks.length, 1);
    expect(tasks.first['id'], 'task-1');
    expect(tasks.first['source_type'], 'manual');
    expect(tasks.first['priority'], 'normal');
    expect(await db.query('task_instances'), hasLength(1));
    expect(await db.query('assets'), hasLength(1));
    expect(await db.query('chat_sessions'), hasLength(1));
    expect(await db.query('chat_messages'), hasLength(1));

    // 资产扩展字段
    final assetColumns = await _columns(db, 'assets');
    for (final column in <String>[
      'purchase_price_minor',
      'renewal_price_minor',
      'currency_code',
      'billing_cycle_unit',
      'billing_cycle_value',
      'auto_renew_enabled',
      'last_renewed_at',
      'last_checked_at',
      'health_status',
      'expiry_source',
      'expiry_verified_at',
    ]) {
      expect(assetColumns, contains(column), reason: 'assets 缺少 $column');
    }
    final asset = (await db.query('assets')).first;
    expect(asset['health_status'], 'unknown');

    // 新增表齐全
    for (final table in <String>[
      'mfa_categories',
      'mfa_accounts',
      'asset_mfa_relations',
      'knowledge_categories',
      'knowledge_documents',
      'knowledge_tags',
      'knowledge_document_tags',
      'knowledge_document_versions',
      'knowledge_drafts',
      'knowledge_files',
      'knowledge_document_attachments',
      'knowledge_version_attachments',
      'knowledge_asset_relations',
      'knowledge_task_relations',
      'knowledge_task_instance_relations',
      'knowledge_document_links',
      'tool_favorites',
      'tool_usage_stats',
      'tool_module_preferences',
      'ssl_check_records',
      'network_check_records',
      'backup_records',
      'asset_renewal_records',
    ]) {
      expect(await _tableExists(db, table), isTrue, reason: '缺少表 $table');
    }

    // 内置分类：15 个一级知识分类 + 7 个 MFA 分类
    final roots = await db.query(
      'knowledge_categories',
      where: 'parent_id IS NULL',
    );
    expect(roots.length, 15);
    final otherKnowledge = await db.query(
      'knowledge_categories',
      where: 'id = ?',
      whereArgs: <Object?>['other'],
    );
    expect(otherKnowledge, hasLength(1));
    final mfaCategories = await db.query('mfa_categories');
    expect(mfaCategories.length, 7);
    expect(mfaCategories.any((row) => row['id'] == 'mfa_other'), isTrue);

    // 二级分类初始化
    final children = await db.query(
      'knowledge_categories',
      where: 'parent_id IS NOT NULL',
    );
    expect(children.length, greaterThan(30));

    await database.close();
  });

  test('重复打开数据库不会重复写入内置分类（幂等）', () async {
    await createV4Database();
    var database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final firstCount = (await database.db.query('knowledge_categories')).length;
    await database.close();

    database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final secondCount = (await database.db.query(
      'knowledge_categories',
    )).length;
    expect(secondCount, firstCount);
    await database.close();
  });
}

Future<Set<String>> _columns(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA table_info($table)');
  return <String>{for (final row in rows) (row['name'] as String?) ?? ''};
}

Future<bool> _tableExists(Database db, String table) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
    <Object?>[table],
  );
  return rows.isNotEmpty;
}
