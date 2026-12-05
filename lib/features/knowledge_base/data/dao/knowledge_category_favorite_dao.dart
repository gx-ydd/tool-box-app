import 'package:sqflite/sqflite.dart';

import '../../../../core/database/schema_v6.dart';
import '../../../../core/utils/date_time_utils.dart';

/// 知识库首页常用分类访问对象。
///
/// 表结构见 [SchemaV6]：主键为分类 ID，只保存排序与时间戳，
/// 分类名称、图标、路径与文档数量全部在查询时关联取得，因此分类改名或移动后
/// 首页入口自动保持最新，无需回写数据。
class KnowledgeCategoryFavoriteDao {
  KnowledgeCategoryFavoriteDao(this._db);

  final Database _db;

  static const String table = SchemaV6.table;

  int get _now => DateTimeUtils.toUtcMs(DateTime.now());

  /// 常用分类 ID（按首页展示顺序）。
  Future<List<String>> ids() async {
    final rows = await _db.query(
      table,
      columns: <String>['category_id'],
      orderBy: 'sort_order ASC, category_id ASC',
    );
    return <String>[
      for (final row in rows)
        if (row['category_id'] is String) row['category_id'] as String,
    ];
  }

  Future<bool> contains(String categoryId) async {
    final rows = await _db.query(
      table,
      columns: <String>['category_id'],
      where: 'category_id = ?',
      whereArgs: <Object?>[categoryId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 添加到首页；已存在时返回 `false`（不产生重复入口）。
  Future<bool> add(String categoryId) async {
    if (await contains(categoryId)) return false;
    final rows = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $table',
    );
    final nextOrder = (rows.first['n'] as int?) ?? 0;
    await _db.insert(table, <String, Object?>{
      'category_id': categoryId,
      'sort_order': nextOrder,
      'created_at': _now,
      'updated_at': _now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    return true;
  }

  /// 从首页移除快捷入口；只删除关联关系，不影响分类与文档。
  Future<bool> remove(String categoryId) async {
    final removed = await _db.delete(
      table,
      where: 'category_id = ?',
      whereArgs: <Object?>[categoryId],
    );
    return removed > 0;
  }

  Future<void> reorder(List<String> categoryIds) async {
    final batch = _db.batch();
    for (var i = 0; i < categoryIds.length; i++) {
      batch.update(
        table,
        <String, Object?>{'sort_order': i, 'updated_at': _now},
        where: 'category_id = ?',
        whereArgs: <Object?>[categoryIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 用给定顺序整体替换（单事务），用于默认入口初始化与恢复默认。
  Future<void> setAll(List<String> categoryIds) async {
    final now = _now;
    await _db.transaction((txn) async {
      await txn.delete(table);
      for (var i = 0; i < categoryIds.length; i++) {
        await txn.insert(table, <String, Object?>{
          'category_id': categoryIds[i],
          'sort_order': i,
          'created_at': now,
          'updated_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  /// 清理已被删除分类的残留入口。
  ///
  /// 正常情况下由外键 `ON DELETE CASCADE` 保证；该方法是历史数据或
  /// 未开启外键时的兜底，幂等且不会动有效入口。
  Future<int> pruneOrphans() async {
    return _db.rawDelete('''
      DELETE FROM $table
      WHERE category_id NOT IN (SELECT id FROM knowledge_categories)
    ''');
  }
}
