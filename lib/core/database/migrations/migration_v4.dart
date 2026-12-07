import 'package:sqflite/sqflite.dart';
import '../../utils/logger_utils.dart';

/// v3 -> v4：通知调度状态升级为可对账的六态模型。
///
/// 只追加列并回填历史状态，不改动任务与执行记录的其他字段。
/// 旧的 `notification_state` 列保留（SQLite 删除列代价高且无必要），
/// 应用不再写入它，读取时作为兜底。
class MigrationV4 {
  MigrationV4._();

  static Future<void> run(Database db) async {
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
}
