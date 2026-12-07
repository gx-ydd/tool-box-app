import 'package:sqflite/sqflite.dart';
import '../../utils/logger_utils.dart';
import '../schema/asset_schema.dart';

/// v2 -> v3：新增 IT 资产、识别批次与资产任务关联。
///
/// 迁移原则：
/// - 只新增表与索引，不触碰任何已有任务、执行记录、分类与聊天数据；
/// - 表定义与 `_createLatestSchema` 复用同一份 SQL，保证全新安装与升级一致；
/// - 所有语句幂等（IF NOT EXISTS），重复执行不会报错。
class MigrationV3 {
  MigrationV3._();

  static Future<void> run(Database db) async {
    final batch = db.batch();

    batch.execute(AssetSchema.assetsTableSql);
    batch.execute(AssetSchema.importBatchesTableSql);
    batch.execute(AssetSchema.assetTaskLinksTableSql);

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
}
