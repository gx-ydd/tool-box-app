import 'package:sqflite/sqflite.dart';

import '../schema_v7.dart';
import '../../utils/logger_utils.dart';

/// v6 -> v7：备份记录支持部分成功与通知同步状态。
///
/// 只重建 `backup_records` 一张本地记录表（无外键依赖、数据量极小），
/// 业务表、任务、资产、知识库、MFA 数据全部不动。
class MigrationV7 {
  MigrationV7._();

  static Future<void> run(Database db) async {
    await SchemaV7.apply(db);
    LoggerUtils.i('数据库已升级到 v7：备份记录部分成功状态与通知同步字段');
  }
}
