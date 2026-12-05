import 'package:sqflite/sqflite.dart';

/// V3.3.0（schema v6）：知识库首页常用分类。
///
/// 设计约定：
/// - 只新增一张关系表与索引，不重建、不改动任何已有表；
/// - 主键即分类 ID，一个分类只允许添加一次；
/// - 不复制分类名称、图标与文档数量，查询时关联 `knowledge_categories` 取实时数据，
///   因此分类改名、移动后首页入口自动显示最新名称与路径；
/// - 分类删除时由外键级联清理，不会残留无效入口。
class SchemaV6 {
  SchemaV6._();

  static const int version = 6;

  static const String table = 'knowledge_category_favorites';

  static const String indexName = 'idx_knowledge_category_favorites_sort';

  /// 建表与索引语句。全部使用 `IF NOT EXISTS`，迁移脚本可重复执行。
  static const List<String> statements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS $table (
      category_id TEXT PRIMARY KEY NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      FOREIGN KEY (category_id)
        REFERENCES knowledge_categories(id)
        ON DELETE CASCADE
    )
    ''',
    'CREATE INDEX IF NOT EXISTS $indexName '
        'ON $table (sort_order, category_id)',
  ];

  static Future<void> apply(DatabaseExecutor db) async {
    for (final statement in statements) {
      await db.execute(statement);
    }
  }
}
