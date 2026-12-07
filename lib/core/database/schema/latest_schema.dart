import 'package:sqflite/sqflite.dart';

import '../../../features/tasks/data/models/builtin_categories.dart';
import '../schema_v5.dart';
import '../schema_v6.dart';
import '../schema_v7.dart';
import 'asset_schema.dart';

/// 全新安装时直接创建最新 schema（不执行历史迁移脚本）。
///
/// 与 `migrations/` 下脚本的关系：
/// - 新装用户：`create()` 一次性建全表，再由 `seedBuiltinCategories()` 写入内置分类；
/// - 升级用户：由 `MigrationRegistry` 逐版本执行脚本，两条路径最终结构必须一致
///   （由 `test/database_migration_test.dart` 对比校验）。
class LatestSchema {
  LatestSchema._();

  static Future<void> create(Database db) async {
    final batch = db.batch();

    // 任务分类表
    batch.execute('''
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
    ''');
    batch.execute(
      'CREATE INDEX idx_categories_sort ON task_categories(is_enabled, sort_order)',
    );

    // 任务定义表
    batch.execute('''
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
    ''');
    batch.execute(
      'CREATE INDEX idx_tasks_active ON tasks(is_active, deleted_at)',
    );
    batch.execute('CREATE INDEX idx_tasks_category ON tasks(category_id)');
    batch.execute('CREATE INDEX idx_tasks_source ON tasks(source_task_id)');
    batch.execute('CREATE INDEX idx_tasks_chain ON tasks(task_chain_id)');

    // 任务执行记录表
    batch.execute('''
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
    ''');
    // 同一任务的同一计划时间只允许存在一条记录，避免周期生成重复。
    batch.execute(
      'CREATE UNIQUE INDEX idx_instances_task_scheduled '
      'ON task_instances(task_id, scheduled_at)',
    );
    batch.execute(
      'CREATE INDEX idx_instances_status ON task_instances(status)',
    );
    batch.execute(
      'CREATE INDEX idx_instances_reminder ON task_instances(reminder_at)',
    );
    batch.execute('CREATE INDEX idx_instances_task ON task_instances(task_id)');
    batch.execute(
      'CREATE INDEX idx_instances_completed ON task_instances(completed_at)',
    );
    batch.execute(
      'CREATE INDEX idx_instances_notification_status '
      'ON task_instances(notification_status)',
    );
    batch.execute(
      'CREATE INDEX idx_instances_category ON task_instances(category_id)',
    );

    // 任务操作日志表
    batch.execute('''
      CREATE TABLE task_action_logs (
        id TEXT PRIMARY KEY,
        task_instance_id TEXT NOT NULL,
        action_type TEXT NOT NULL,
        old_value TEXT,
        new_value TEXT,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (task_instance_id) REFERENCES task_instances(id) ON DELETE CASCADE
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_logs_instance ON task_action_logs(task_instance_id, created_at)',
    );

    // AI 会话表
    batch.execute('''
      CREATE TABLE chat_sessions (
        id TEXT PRIMARY KEY,
        title TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_sessions_updated ON chat_sessions(updated_at)',
    );

    // AI 聊天记录表
    batch.execute('''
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
    ''');
    batch.execute(
      'CREATE INDEX idx_messages_session ON chat_messages(session_id, created_at)',
    );

    // AI 任务操作计划表
    batch.execute('''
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
    ''');
    batch.execute(
      'CREATE INDEX idx_ai_ops_message ON ai_task_operations(message_id, created_at)',
    );
    batch.execute(
      'CREATE INDEX idx_ai_ops_status ON ai_task_operations(status, expires_at)',
    );

    // IT 资产表（V3 新增）
    batch.execute(AssetSchema.assetsTableSql);
    batch.execute(
      'CREATE UNIQUE INDEX idx_assets_identity ON assets(identity_key) '
      'WHERE identity_key IS NOT NULL',
    );
    batch.execute('CREATE INDEX idx_assets_type ON assets(asset_type, status)');
    batch.execute('CREATE INDEX idx_assets_expires ON assets(expires_at)');
    batch.execute('CREATE INDEX idx_assets_provider ON assets(provider)');

    // 资产识别批次表（V3 新增）
    batch.execute(AssetSchema.importBatchesTableSql);

    // 资产与任务关联表（V3 新增）
    batch.execute(AssetSchema.assetTaskLinksTableSql);
    batch.execute(
      'CREATE UNIQUE INDEX idx_asset_links_unique '
      'ON asset_task_links(asset_id, task_id)',
    );
    batch.execute(
      'CREATE INDEX idx_asset_links_task ON asset_task_links(task_id)',
    );

    await batch.commit(noResult: true);

    // V3.2.0：新增 MFA、知识库、工具、SSL、备份等表，并扩展既有表字段。
    await SchemaV5.apply(db);

    // V3.3.0：知识库首页常用分类。
    await SchemaV6.apply(db);

    // V3.3.1：备份记录补充「部分成功」与通知同步状态（重建 backup_records）。
    await SchemaV7.apply(db);
  }

  static Future<void> seedBuiltinCategories(DatabaseExecutor db) async {
    final batch = db.batch();
    for (final category in BuiltinCategories.build()) {
      batch.insert(
        'task_categories',
        category.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }
}
