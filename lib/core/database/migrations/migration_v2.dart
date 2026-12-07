import 'package:sqflite/sqflite.dart';

import '../schema/latest_schema.dart';
import '../../utils/logger_utils.dart';

/// v1 -> v2：新增分类体系、到期时间、任务链与 AI 操作记录。
///
/// 迁移原则：
/// - 不重建任何表、不修改历史 ID/时间/状态/周期规则；
/// - 历史任务统一归入「其他」分类，不做标题猜测；
/// - 新增列使用默认值，保证 `ALTER TABLE` 可安全执行。
class MigrationV2 {
  MigrationV2._();

  static Future<void> run(Database db) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE IF NOT EXISTS task_categories (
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
      "ALTER TABLE tasks ADD COLUMN category_id TEXT NOT NULL DEFAULT 'other'",
    );
    batch.execute('ALTER TABLE tasks ADD COLUMN expires_at INTEGER');
    batch.execute('ALTER TABLE tasks ADD COLUMN advance_reminder_days INTEGER');
    batch.execute('ALTER TABLE tasks ADD COLUMN source_task_id TEXT');
    batch.execute('ALTER TABLE tasks ADD COLUMN source_task_instance_id TEXT');
    batch.execute('ALTER TABLE tasks ADD COLUMN task_chain_id TEXT');
    batch.execute(
      'ALTER TABLE tasks ADD COLUMN generation_index INTEGER NOT NULL DEFAULT 0',
    );

    batch.execute(
      "ALTER TABLE task_instances ADD COLUMN category_id TEXT NOT NULL DEFAULT 'other'",
    );
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN category_name_snapshot TEXT',
    );
    batch.execute('ALTER TABLE task_instances ADD COLUMN expires_at INTEGER');

    batch.execute('''
      CREATE TABLE IF NOT EXISTS ai_task_operations (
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
      'CREATE INDEX IF NOT EXISTS idx_categories_sort '
      'ON task_categories(is_enabled, sort_order)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_category ON tasks(category_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_source ON tasks(source_task_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_chain ON tasks(task_chain_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_instances_category '
      'ON task_instances(category_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_ops_message '
      'ON ai_task_operations(message_id, created_at)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_ops_status '
      'ON ai_task_operations(status, expires_at)',
    );

    await batch.commit(noResult: true);

    // 先写入内置分类，再回填历史数据，确保快照能取到分类名称。
    await LatestSchema.seedBuiltinCategories(db);

    // 历史任务定义保留原有数据，仅补齐分类字段与任务链根节点。
    await db.rawUpdate(
      "UPDATE tasks SET category_id = 'other' "
      "WHERE category_id IS NULL OR category_id = ''",
    );
    await db.rawUpdate(
      'UPDATE tasks SET task_chain_id = id WHERE task_chain_id IS NULL',
    );

    // 历史执行记录按任务定义补齐分类快照。
    await db.rawUpdate('''
      UPDATE task_instances
      SET category_id = (
            SELECT t.category_id FROM tasks t WHERE t.id = task_instances.task_id
          ),
          category_name_snapshot = COALESCE((
            SELECT c.name FROM task_categories c
            WHERE c.id = (
              SELECT t.category_id FROM tasks t WHERE t.id = task_instances.task_id
            )
          ), '其他')
      WHERE category_name_snapshot IS NULL
    ''');

    LoggerUtils.i('数据库已升级到 v2：分类体系、到期时间、任务链与 AI 操作记录');
  }
}
