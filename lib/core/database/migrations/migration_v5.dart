import 'package:sqflite/sqflite.dart';
import '../../utils/logger_utils.dart';
import '../schema_v5.dart';

/// v4 -> v5：V3.2.0 工作台、MFA、知识库、工具、SSL 与备份。
///
/// 迁移原则：
/// - 只新增表与列，不重建任何已有表，历史任务/资产/聊天记录保持不变；
/// - 新增列全部带默认值，旧数据语义不变（任务来源统一回填 `manual`）；
/// - 内置分类使用稳定 ID，重复执行不会产生重复数据；
/// - 全文检索索引失败时降级为 LIKE，不阻塞升级。
class MigrationV5 {
  MigrationV5._();

  static Future<void> run(Database db) async {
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
}
