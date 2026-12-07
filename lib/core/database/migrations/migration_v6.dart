import 'package:sqflite/sqflite.dart';

import '../schema_v6.dart';
import '../../utils/logger_utils.dart';

/// v5 -> v6：新增知识库首页常用分类。
///
/// 迁移原则：
/// - 只新增一张关系表与索引，历史分类、文档、附件、任务、资产全部不动；
/// - 表结构使用 `IF NOT EXISTS`，重复执行不会报错；
/// - 不在此处写入默认常用分类：默认入口属于用户偏好，
///   由 `KnowledgeShortcutService` 在数据库就绪后一次性初始化。
class MigrationV6 {
  MigrationV6._();

  static Future<void> run(Database db) async {
    await SchemaV6.apply(db);
    LoggerUtils.i('数据库已升级到 v6：知识库首页常用分类');
  }
}
