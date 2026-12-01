import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import '../utils/logger_utils.dart';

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
  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? await _defaultPath();

    final database = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchemaV1(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await _migrate(db, oldVersion, newVersion);
        },
        onDowngrade: onDatabaseDowngradeDelete,
      ),
    );

    LoggerUtils.i('数据库已打开：$dbPath (v$schemaVersion)');
    return AppDatabase._(database);
  }

  static Future<String> _defaultPath() async {
    final directory = await getApplicationDocumentsDirectory();
    return p.join(directory.path, AppConstants.databaseName);
  }

  Future<void> close() async {
    await db.close();
  }

  static Future<void> _createSchemaV1(Database db) async {
    final batch = db.batch();

    // 任务定义表
    batch.execute('''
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
    ''');
    batch.execute(
      'CREATE INDEX idx_tasks_active ON tasks(is_active, deleted_at)',
    );

    // 任务执行记录表
    batch.execute('''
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

    await batch.commit(noResult: true);
  }

  /// 版本迁移入口。
  ///
  /// 新增版本时：递增 [AppConstants.databaseVersion]，
  /// 并在 `_migrations` 中按 `目标版本号: 脚本` 追加迁移逻辑。
  static Future<void> _migrate(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    LoggerUtils.i('数据库迁移：v$oldVersion -> v$newVersion');
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      final script = _migrations[version];
      if (script == null) continue;
      await script(db);
    }
  }

  /// 迁移脚本表，键为目标版本号。
  static final Map<int, Future<void> Function(Database db)> _migrations =
      <int, Future<void> Function(Database db)>{};
}
