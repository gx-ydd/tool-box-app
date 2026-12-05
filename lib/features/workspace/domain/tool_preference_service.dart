import 'package:sqflite/sqflite.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../core/registry/feature_descriptor.dart';
import '../../../core/registry/feature_registry.dart';
import '../../../core/utils/date_time_utils.dart';

/// 工作台功能偏好服务：收藏、排序、隐藏与最近使用。
///
/// 模块基础定义来自 [FeatureRegistry]（代码注册），
/// 数据库只保存用户偏好，避免路由与图标重复存储。
class ToolPreferenceService {
  ToolPreferenceService(this._db, {bool Function()? usageEnabled})
    : _usageEnabled = usageEnabled ?? (() => true);

  final Database _db;
  final bool Function() _usageEnabled;

  static const String favoriteTable = 'tool_favorites';
  static const String usageTable = 'tool_usage_stats';
  static const String preferenceTable = 'tool_module_preferences';

  /// 全量功能条目（含收藏、隐藏、排序与使用统计）。
  Future<List<FeatureEntry>> entries() async {
    final favorites = await _favoriteMap();
    final usages = await _usageMap();
    final preferences = await _preferenceMap();
    final result = <FeatureEntry>[];
    for (final descriptor in FeatureRegistry.all) {
      if (!descriptor.isEnabled) continue;
      final favorite = favorites[descriptor.moduleId];
      final usage = usages[descriptor.moduleId];
      final preference = preferences[descriptor.moduleId];
      result.add(
        FeatureEntry(
          descriptor: descriptor,
          isFavorite: favorite != null,
          favoriteOrder: favorite ?? 0,
          isHidden: preference?.hidden ?? false,
          userSortOrder: preference?.sortOrder,
          usageCount: usage?.count ?? 0,
          lastUsedAt: usage?.lastUsedAt,
        ),
      );
    }
    return result;
  }

  /// 收藏功能（按用户排序）。
  Future<List<FeatureEntry>> favorites() async {
    final all = await entries();
    final list = all
        .where((entry) => entry.isFavorite && entry.canFavorite)
        .toList();
    list.sort((a, b) => a.favoriteOrder.compareTo(b.favoriteOrder));
    return list
        .take(AppConstants.maxWorkspaceFavorites)
        .toList(growable: false);
  }

  /// 最近使用的工具（不含敏感模块的输入内容，仅统计次数）。
  Future<List<FeatureEntry>> recent({
    int limit = AppConstants.maxRecentTools,
  }) async {
    final all = await entries();
    final list = all
        .where((entry) => (entry.lastUsedAt != null) && !entry.isHidden)
        .toList();
    list.sort((a, b) => b.lastUsedAt!.compareTo(a.lastUsedAt!));
    return list.take(limit).toList(growable: false);
  }

  /// 按分组返回可见功能。
  Future<Map<FeatureGroup, List<FeatureEntry>>> grouped() async {
    final all = await entries();
    final result = <FeatureGroup, List<FeatureEntry>>{};
    for (final group in FeatureGroup.values) {
      final list = all
          .where((entry) => entry.descriptor.group == group && !entry.isHidden)
          .toList();
      list.sort((a, b) {
        final left = a.userSortOrder ?? a.descriptor.sortOrder;
        final right = b.userSortOrder ?? b.descriptor.sortOrder;
        return left.compareTo(right);
      });
      result[group] = list;
    }
    return result;
  }

  Future<bool> isFavorite(String moduleId) async {
    final rows = await _db.query(
      favoriteTable,
      where: 'module_id = ?',
      whereArgs: <Object?>[moduleId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// 切换收藏；返回切换后的状态。
  Future<bool> toggleFavorite(String moduleId) async {
    final descriptor = FeatureRegistry.find(moduleId);
    if (descriptor == null) {
      throw const AppException(AppErrorType.validation, '功能模块不存在');
    }
    if (!descriptor.supportsFavorite) {
      throw const AppException(AppErrorType.validation, '该功能不支持收藏');
    }
    final current = await isFavorite(moduleId);
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    if (current) {
      await _db.delete(
        favoriteTable,
        where: 'module_id = ?',
        whereArgs: <Object?>[moduleId],
      );
      return false;
    }
    final rows = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS n FROM $favoriteTable',
    );
    final nextOrder = (rows.first['n'] as int?) ?? 0;
    await _db.insert(favoriteTable, <String, Object?>{
      'module_id': moduleId,
      'sort_order': nextOrder,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return true;
  }

  Future<void> reorderFavorites(List<String> moduleIds) async {
    if (moduleIds.length > AppConstants.maxWorkspaceFavorites) {
      throw const AppException(
        AppErrorType.validation,
        '最多可收藏 ${AppConstants.maxWorkspaceFavorites} 个功能',
      );
    }
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    final batch = _db.batch();
    for (var i = 0; i < moduleIds.length; i++) {
      batch.update(
        favoriteTable,
        <String, Object?>{'sort_order': i, 'updated_at': now},
        where: 'module_id = ?',
        whereArgs: <Object?>[moduleIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 记录一次使用（只统计次数与时间，不记录任何输入内容）。
  Future<void> recordUsage(String moduleId) async {
    if (!_usageEnabled()) return;
    if (FeatureRegistry.find(moduleId) == null) return;
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    await _db.rawInsert(
      'INSERT INTO $usageTable '
      '(module_id, usage_count, first_used_at, last_used_at) '
      'VALUES (?, 1, ?, ?) '
      'ON CONFLICT(module_id) DO UPDATE SET '
      'usage_count = usage_count + 1, last_used_at = excluded.last_used_at',
      <Object?>[moduleId, now, now],
    );
  }

  Future<void> setHidden(String moduleId, bool hidden) async {
    if (hidden && FeatureRegistry.isCore(moduleId)) {
      throw const AppException(AppErrorType.validation, '核心入口不能被隐藏');
    }
    final now = DateTimeUtils.toUtcMs(DateTime.now());
    await _db.insert(preferenceTable, <String, Object?>{
      'module_id': moduleId,
      'is_hidden': hidden ? 1 : 0,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 恢复默认布局：只清除偏好，不删除模块定义。
  Future<void> resetLayout() async {
    await _db.delete(preferenceTable);
    await _db.delete(favoriteTable);
  }

  /// 清理已下线模块的收藏与偏好。
  Future<int> cleanupUnknownModules() async {
    final valid = FeatureRegistry.all.map((item) => item.moduleId).toSet();
    var removed = 0;
    for (final table in <String>[favoriteTable, usageTable, preferenceTable]) {
      final rows = await _db.query(table, columns: <String>['module_id']);
      for (final row in rows) {
        final moduleId = row['module_id'] as String?;
        if (moduleId == null || valid.contains(moduleId)) continue;
        await _db.delete(
          table,
          where: 'module_id = ?',
          whereArgs: <Object?>[moduleId],
        );
        removed++;
      }
    }
    return removed;
  }

  Future<Map<String, int>> _favoriteMap() async {
    final rows = await _db.query(favoriteTable);
    return <String, int>{
      for (final row in rows)
        (row['module_id'] as String): (row['sort_order'] as int?) ?? 0,
    };
  }

  Future<Map<String, ({int count, DateTime? lastUsedAt})>> _usageMap() async {
    final rows = await _db.query(usageTable);
    return <String, ({int count, DateTime? lastUsedAt})>{
      for (final row in rows)
        (row['module_id'] as String): (
          count: (row['usage_count'] as int?) ?? 0,
          lastUsedAt: row['last_used_at'] == null
              ? null
              : DateTimeUtils.fromUtcMs(row['last_used_at'] as int),
        ),
    };
  }

  Future<Map<String, ({bool hidden, int? sortOrder})>> _preferenceMap() async {
    final rows = await _db.query(preferenceTable);
    return <String, ({bool hidden, int? sortOrder})>{
      for (final row in rows)
        (row['module_id'] as String): (
          hidden: (row['is_hidden'] as int? ?? 0) == 1,
          sortOrder: row['sort_order'] as int?,
        ),
    };
  }
}
