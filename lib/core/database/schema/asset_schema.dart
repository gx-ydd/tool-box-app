/// 资产相关表的建表语句。
///
/// 建表（全新安装）与 v3 迁移共用同一份定义，避免两处 DDL 漂移；
/// 修改资产表结构时**必须**新增迁移版本，不能只改这里。
class AssetSchema {
  AssetSchema._();

  /// 资产表结构，建表与迁移共用同一份定义，避免两处漂移。
  static const String assetsTableSql = '''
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

  static const String importBatchesTableSql = '''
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

  static const String assetTaskLinksTableSql = '''
    CREATE TABLE asset_task_links (
      id TEXT PRIMARY KEY,
      asset_id TEXT NOT NULL,
      task_id TEXT NOT NULL,
      link_type TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      FOREIGN KEY (asset_id) REFERENCES assets(id) ON DELETE CASCADE
    )
  ''';
}
