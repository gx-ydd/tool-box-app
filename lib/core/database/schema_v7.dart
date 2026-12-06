import 'package:sqflite/sqflite.dart';

import '../utils/logger_utils.dart';

/// V3.3.1（schema v7）：备份记录支持「部分成功」与「通知同步状态」。
///
/// 背景：
/// - v5 的 `backup_records.status` 只允许 pending/processing/success/failed/cancelled，
///   而业务数据已恢复、附件需重试的场景既不能宣称成功也不该判为整体失败；
/// - 通知重新注册失败与业务数据恢复失败是两件事，必须分开记录，
///   否则会把「数据已恢复、通知需重试」误报为恢复失败。
///
/// 迁移策略（最小兼容）：
/// - 只重建这一张本地记录表（无外键依赖、数据量极小），不触碰任何业务表；
/// - 原记录全部保留，`status` 取值不变；
/// - 新增 `notification_status` / `notification_error` / `result_json` 三列；
/// - 整段逻辑在 sqflite 的迁移事务内执行，失败整体回滚。
class SchemaV7 {
  SchemaV7._();

  static const int version = 7;

  static const String table = 'backup_records';

  /// 允许的记录状态（新增 `partial_success`）。
  static const String tableSql = '''
    CREATE TABLE IF NOT EXISTS backup_records (
      id TEXT PRIMARY KEY,
      operation_type TEXT NOT NULL CHECK (operation_type IN ('export', 'restore')),
      backup_type TEXT NOT NULL
        CHECK (backup_type IN ('business_data', 'knowledge', 'mfa_encrypted')),
      backup_format_version INTEGER NOT NULL,
      database_schema_version INTEGER,
      app_version TEXT NOT NULL,
      file_name TEXT,
      file_size_bytes INTEGER,
      file_sha256 TEXT,
      is_encrypted INTEGER NOT NULL DEFAULT 1 CHECK (is_encrypted IN (0, 1)),
      item_count_json TEXT NOT NULL DEFAULT '{}',
      status TEXT NOT NULL
        CHECK (status IN ('pending', 'processing', 'success', 'partial_success',
          'failed', 'cancelled')),
      error_message TEXT,
      notification_status TEXT NOT NULL DEFAULT 'pending'
        CHECK (notification_status IN ('pending', 'synced', 'failed', 'skipped')),
      notification_error TEXT,
      result_json TEXT,
      started_at INTEGER NOT NULL,
      completed_at INTEGER
    )
  ''';

  static const List<String> indexSql = <String>[
    'CREATE INDEX IF NOT EXISTS idx_backup_records_type '
        'ON backup_records(backup_type, started_at)',
    'CREATE INDEX IF NOT EXISTS idx_backup_records_status '
        'ON backup_records(status)',
  ];

  /// 应用结构；已符合 v7 定义时为幂等空操作。
  static Future<void> apply(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.isEmpty) {
      // v1~v4 升到 v5 时已建表；此处兜底处理极端情况（表被手工删除）。
      await db.execute(tableSql);
      for (final statement in indexSql) {
        await db.execute(statement);
      }
      return;
    }
    final names = columns.map((row) => row['name'] as String).toSet();
    if (names.contains('notification_status') &&
        names.contains('result_json')) {
      return;
    }

    LoggerUtils.i('重建 backup_records：补充部分成功状态与通知同步字段');
    await db.execute('DROP TABLE IF EXISTS backup_records_v7');
    await db.execute(
      tableSql.replaceFirst(RegExp('backup_records'), 'backup_records_v7'),
    );
    await db.execute('''
      INSERT INTO backup_records_v7 (
        id, operation_type, backup_type, backup_format_version,
        database_schema_version, app_version, file_name, file_size_bytes,
        file_sha256, is_encrypted, item_count_json, status, error_message,
        notification_status, notification_error, result_json,
        started_at, completed_at
      )
      SELECT
        id, operation_type, backup_type, backup_format_version,
        database_schema_version, app_version, file_name, file_size_bytes,
        file_sha256, is_encrypted, item_count_json, status, error_message,
        'pending', NULL, NULL,
        started_at, completed_at
      FROM backup_records
    ''');
    await db.execute('DROP TABLE backup_records');
    await db.execute('ALTER TABLE backup_records_v7 RENAME TO backup_records');
    for (final statement in indexSql) {
      await db.execute(statement);
    }
    LoggerUtils.i('backup_records 已升级到 v7 定义');
  }
}
