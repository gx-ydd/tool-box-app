import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:zodiac/core/database/app_database.dart';
import 'package:zodiac/core/database/schema_v6.dart';
import 'package:zodiac/core/utils/logger_utils.dart';
import 'package:zodiac/features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';

/// v5 -> v6：知识库首页常用分类表。
void main() {
  late Directory dir;
  late String dbPath;

  setUpAll(() {
    LoggerUtils.configure(enableVerbose: false);
    sqfliteFfiInit();
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('zodiac_v6_');
    dbPath = p.join(dir.path, 'zodiac_ops.db');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  /// 构造一个 v5 版本数据库：只建 v6 迁移涉及的历史表，并写入一条历史分类。
  Future<void> createV5Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE knowledge_categories (
              id TEXT PRIMARY KEY,
              parent_id TEXT,
              name TEXT NOT NULL,
              normalized_name TEXT NOT NULL,
              description TEXT,
              icon_key TEXT,
              color TEXT,
              sort_order INTEGER NOT NULL DEFAULT 0,
              is_system INTEGER NOT NULL DEFAULT 0,
              is_enabled INTEGER NOT NULL DEFAULT 1,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
          await db.insert('knowledge_categories', <String, Object?>{
            'id': 'legacy',
            'parent_id': null,
            'name': '历史分类',
            'normalized_name': '历史分类',
            'sort_order': 0,
            'is_system': 0,
            'is_enabled': 1,
            'created_at': 1,
            'updated_at': 1,
          });
        },
      ),
    );
    await db.close();
  }

  test('全新安装即包含常用分类表与索引', () async {
    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    try {
      final db = database.db;
      // 版本号随迁移递增；此处只断言「已升到当前最新版本」。
      expect(await db.getVersion(), AppDatabase.schemaVersion);

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        <Object?>[SchemaV6.table],
      );
      expect(tables, hasLength(1));

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = ?",
        <Object?>[SchemaV6.indexName],
      );
      expect(indexes, hasLength(1));
    } finally {
      await database.close();
    }
  });

  test('v5 升级到 v6：新表创建且历史分类完整保留', () async {
    await createV5Database();

    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    try {
      final db = database.db;
      expect(await db.getVersion(), AppDatabase.schemaVersion);

      final legacy = await db.query(
        'knowledge_categories',
        where: 'id = ?',
        whereArgs: <Object?>['legacy'],
      );
      expect(legacy, hasLength(1), reason: '迁移不得影响历史分类');
      expect(legacy.first['name'], '历史分类');

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        <Object?>[SchemaV6.table],
      );
      expect(tables, hasLength(1));
    } finally {
      await database.close();
    }
  });

  test('分类删除时快捷入口被外键级联清理', () async {
    await createV5Database();
    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    try {
      final db = database.db;
      final dao = KnowledgeCategoryFavoriteDao(db);
      expect(await dao.add('legacy'), isTrue);
      expect(await dao.add('legacy'), isFalse, reason: '同一分类只允许添加一次');
      expect(await dao.ids(), <String>['legacy']);

      await db.delete(
        'knowledge_categories',
        where: 'id = ?',
        whereArgs: <Object?>['legacy'],
      );

      expect(await dao.ids(), isEmpty);
    } finally {
      await database.close();
    }
  });

  test('迁移脚本可重复执行（幂等）', () async {
    final database = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    try {
      final db = database.db;
      await SchemaV6.apply(db);
      await SchemaV6.apply(db);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        <Object?>[SchemaV6.table],
      );
      expect(tables, hasLength(1));
    } finally {
      await database.close();
    }
  });
}
