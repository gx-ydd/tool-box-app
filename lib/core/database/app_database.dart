import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/tasks/data/models/builtin_categories.dart';
import '../constants/app_constants.dart';
import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';
import 'schema_v5.dart';
import 'schema_v6.dart';
import 'schema_v7.dart';

/// SQLite 数据库访问入口。
///
/// 职责：
/// - 打开/关闭数据库；
/// - 创建表结构与索引；
/// - 版本升级与迁移；
/// - 开启外键约束。
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = AppConstants.databaseVersion;

  /// 打开数据库。
  ///
  /// [factory] 与 [path] 仅用于测试注入（如 `sqflite_common_ffi`）。
  /// [version] 仅用于测试「版本不兼容」场景，正式运行始终使用
  /// [AppDatabase.schemaVersion]。
  ///
  /// 版本策略（V3.3.1 起）：
  /// - 升级：逐版本执行迁移脚本，缺脚本立即失败，由 sqflite 事务整体回滚；
  /// - 降级：**拒绝打开**，绝不删除数据库。用户降级安装旧版本时，
  ///   必须看到明确提示并保留全部数据，升级回新版本后可继续使用。
  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
    int? version,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? await _defaultPath();
    final targetVersion = version ?? schemaVersion;

    final database = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: targetVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createLatestSchema(db);
          await _seedCategories(db);
          await SchemaV5.seed(db);
          await KnowledgeFts.ensure(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _migrate(db, oldVersion, newVersion);
        },
        onDowngrade: (db, oldVersion, newVersion) async {
          // 保留原数据库：只抛错，不执行任何删除/重建操作。
          // sqflite 会在事务中调用本回调，抛错后事务回滚、版本号保持不变。
          final error = DatabaseVersionException(
            reason: DatabaseVersionReason.downgrade,
            fileVersion: oldVersion,
            codeVersion: newVersion,
            message:
                '数据库版本（v$oldVersion）高于当前应用版本（v$newVersion），'
                '为避免数据丢失已停止打开。请安装最新版本后重试。',
            detail:
                'downgrade refused: file=v$oldVersion code=v$newVersion path=$dbPath',
          );
          LoggerUtils.e(error.message, error: error);
          throw error;
        },
      ),
    );

    LoggerUtils.i('数据库已打开：$dbPath (v$targetVersion)');
    return AppDatabase._(database);
  }

  static Future<String> _defaultPath() async {
    final directory = await getApplicationDocumentsDirectory();
    return p.join(directory.path, AppConstants.databaseName);
  }

  Future<void> close() async {
    await db.close();
  }

  // ---------------------------------------------------------------- 建表

  /// 直接创建最新版本的完整表结构（全新安装路径）。
  static Future<void> _createLatestSchema(Database db) async {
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
    batch.execute(_assetsTableSql);
    batch.execute(
      'CREATE UNIQUE INDEX idx_assets_identity ON assets(identity_key) '
      'WHERE identity_key IS NOT NULL',
    );
    batch.execute('CREATE INDEX idx_assets_type ON assets(asset_type, status)');
    batch.execute('CREATE INDEX idx_assets_expires ON assets(expires_at)');
    batch.execute('CREATE INDEX idx_assets_provider ON assets(provider)');

    // 资产识别批次表（V3 新增）
    batch.execute(_importBatchesTableSql);

    // 资产与任务关联表（V3 新增）
    batch.execute(_assetTaskLinksTableSql);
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

  /// 资产表结构，建表与迁移共用同一份定义，避免两处漂移。
  static const String _assetsTableSql = '''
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
  ''';

  static const String _importBatchesTableSql = '''
    CREATE TABLE asset_import_batches (
      id TEXT PRIMARY KEY,
      source TEXT NOT NULL,
      ocr_engine TEXT NOT NULL,
      token_count INTEGER NOT NULL DEFAULT 0,
      row_count INTEGER NOT NULL DEFAULT 0,
      asset_count INTEGER NOT NULL DEFAULT 0,
      imported_count INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL,
      warnings TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
  ''';

  static const String _assetTaskLinksTableSql = '''
    CREATE TABLE asset_task_links (
      id TEXT PRIMARY KEY,
      asset_id TEXT NOT NULL,
      task_id TEXT NOT NULL,
      link_type TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE CASCADE
    )
  ''';

  /// 写入内置分类（幂等：已存在的 id 不覆盖用户修改）。
  static Future<void> _seedCategories(DatabaseExecutor db) async {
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

  // ---------------------------------------------------------------- 迁移

  /// 版本迁移入口。
  ///
  /// 新增版本时：递增 [AppConstants.databaseVersion]，
  /// 并在 `_migrations` 中按 `目标版本号: 脚本` 追加迁移逻辑。
  /// 每个迁移脚本在 sqflite 提供的同一事务中执行，失败会整体回滚。
  ///
  /// 缺少迁移脚本时**立即失败**（V3.3.1 起）：早期实现用 `continue` 跳过，
  /// 会导致 user_version 被错误提升而表结构仍停留在旧版本，
  /// 后续写入直接报「no such column」，属于不可恢复的数据损坏。
  static Future<void> _migrate(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    LoggerUtils.i('数据库迁移：v$oldVersion -> v$newVersion');
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      final script = _migrations[version];
      if (script == null) {
        final error = DatabaseVersionException(
          reason: DatabaseVersionReason.missingMigration,
          fileVersion: oldVersion,
          codeVersion: newVersion,
          message:
              '数据库升级缺少 v$version 的迁移脚本，已停止升级以保护现有数据。'
              '请安装完整版本后重试，或联系开发者。',
          detail:
              'missing migration script for version $version '
              '(from v$oldVersion to v$newVersion)',
        );
        LoggerUtils.e(error.message, error: error);
        throw error;
      }
      LoggerUtils.i('执行迁移脚本 v$version');
      await script(db);
    }
  }

  static final Map<int, Future<void> Function(Database db)> _migrations =
      <int, Future<void> Function(Database db)>{
        2: _migrateToV2,
        3: _migrateToV3,
        4: _migrateToV4,
        5: _migrateToV5,
        6: _migrateToV6,
        7: _migrateToV7,
      };

  /// v1 -> v2：新增分类体系、到期时间、任务链与 AI 操作记录。
  ///
  /// 迁移原则：
  /// - 不重建任何表、不修改历史 ID/时间/状态/周期规则；
  /// - 历史任务统一归入「其他」分类，不做标题猜测；
  /// - 新增列使用默认值，保证 `ALTER TABLE` 可安全执行。
  static Future<void> _migrateToV2(Database db) async {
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
    await _seedCategories(db);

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

  /// v2 -> v3：新增 IT 资产、识别批次与资产任务关联。
  ///
  /// 迁移原则：
  /// - 只新增表与索引，不触碰任何已有任务、执行记录、分类与聊天数据；
  /// - 表定义与 `_createLatestSchema` 复用同一份 SQL，保证全新安装与升级一致；
  /// - 所有语句幂等（IF NOT EXISTS），重复执行不会报错。
  static Future<void> _migrateToV3(Database db) async {
    final batch = db.batch();

    batch.execute(_assetsTableSql);
    batch.execute(_importBatchesTableSql);
    batch.execute(_assetTaskLinksTableSql);

    batch.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_assets_identity ON assets(identity_key) '
      'WHERE identity_key IS NOT NULL',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_assets_type ON assets(asset_type, status)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_assets_expires ON assets(expires_at)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_assets_provider ON assets(provider)',
    );
    batch.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_asset_links_unique '
      'ON asset_task_links(asset_id, task_id)',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_asset_links_task ON asset_task_links(task_id)',
    );

    await batch.commit(noResult: true);
    LoggerUtils.i('数据库已升级到 v3：IT 资产、识别批次与资产任务关联');
  }

  /// v3 -> v4：通知调度状态升级为可对账的六态模型。
  ///
  /// 只追加列并回填历史状态，不改动任务与执行记录的其他字段。
  /// 旧的 `notification_state` 列保留（SQLite 删除列代价高且无必要），
  /// 应用不再写入它，读取时作为兜底。
  static Future<void> _migrateToV4(Database db) async {
    final batch = db.batch();
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN notification_status '
      "TEXT NOT NULL DEFAULT 'pending'",
    );
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN notification_scheduled_at INTEGER',
    );
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN notification_error TEXT',
    );
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN '
      'notification_retry_count INTEGER NOT NULL DEFAULT 0',
    );
    batch.execute(
      'ALTER TABLE task_instances ADD COLUMN notification_last_checked_at INTEGER',
    );
    batch.execute(
      'CREATE INDEX IF NOT EXISTS idx_instances_notification_status '
      'ON task_instances(notification_status)',
    );
    await batch.commit(noResult: true);

    // 历史状态回填：旧值 -> 新六态。
    await db.rawUpdate(
      'UPDATE task_instances SET notification_status = CASE notification_state '
      "WHEN 'scheduled' THEN 'scheduled' "
      "WHEN 'failed' THEN 'failed' "
      "WHEN 'cancelled' THEN 'cancelled' "
      "ELSE 'pending' END",
    );
    // 已注册但缺少计划时间的，用当前提醒时间补齐，便于后续检测漂移。
    await db.rawUpdate(
      'UPDATE task_instances SET notification_scheduled_at = reminder_at '
      "WHERE notification_status IN ('scheduled', 'deferred') "
      'AND notification_scheduled_at IS NULL',
    );

    LoggerUtils.i('数据库已升级到 v4：通知六态状态、失败重试与检查时间');
  }

  /// v4 -> v5：V3.2.0 工作台、MFA、知识库、工具、SSL 与备份。
  ///
  /// 迁移原则：
  /// - 只新增表与列，不重建任何已有表，历史任务/资产/聊天记录保持不变；
  /// - 新增列全部带默认值，旧数据语义不变（任务来源统一回填 `manual`）；
  /// - 内置分类使用稳定 ID，重复执行不会产生重复数据；
  /// - 全文检索索引失败时降级为 LIKE，不阻塞升级。
  static Future<void> _migrateToV5(Database db) async {
    await SchemaV5.apply(db);
    await SchemaV5.seed(db);

    // 历史任务来源统一回填为 manual，避免用默认值改变历史语义后仍显示为空。
    await db.rawUpdate(
      "UPDATE tasks SET source_type = 'manual' "
      "WHERE source_type IS NULL OR source_type = ''",
    );
    await db.rawUpdate(
      "UPDATE tasks SET priority = 'normal' "
      "WHERE priority IS NULL OR priority = ''",
    );
    // 会话最后消息时间用于悬浮窗历史会话排序（历史库可能没有聊天表）。
    if (await SchemaV5.tableExists(db, 'chat_sessions')) {
      await db.rawUpdate('''
        UPDATE chat_sessions
        SET last_message_at = (
          SELECT MAX(m.created_at) FROM chat_messages m
          WHERE m.session_id = chat_sessions.id
        )
        WHERE last_message_at IS NULL
      ''');
    }

    await KnowledgeFts.ensure(db);
    LoggerUtils.i('数据库已升级到 v5：MFA、知识库、工具与备份');
  }

  /// v5 -> v6：新增知识库首页常用分类。
  ///
  /// 迁移原则：
  /// - 只新增一张关系表与索引，历史分类、文档、附件、任务、资产全部不动；
  /// - 表结构使用 `IF NOT EXISTS`，重复执行不会报错；
  /// - 不在此处写入默认常用分类：默认入口属于用户偏好，
  ///   由 `KnowledgeShortcutService` 在数据库就绪后一次性初始化。
  static Future<void> _migrateToV6(Database db) async {
    await SchemaV6.apply(db);
    LoggerUtils.i('数据库已升级到 v6：知识库首页常用分类');
  }

  /// v6 -> v7：备份记录支持部分成功与通知同步状态。
  ///
  /// 只重建 `backup_records` 一张本地记录表（无外键依赖、数据量极小），
  /// 业务表、任务、资产、知识库、MFA 数据全部不动。
  static Future<void> _migrateToV7(Database db) async {
    await SchemaV7.apply(db);
    LoggerUtils.i('数据库已升级到 v7：备份记录部分成功状态与通知同步字段');
  }
}
