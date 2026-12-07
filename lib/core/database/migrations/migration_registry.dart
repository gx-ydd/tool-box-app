import 'package:sqflite/sqflite.dart';

import '../../exceptions/app_exception.dart';
import '../../utils/logger_utils.dart';
import 'migration_v2.dart';
import 'migration_v3.dart';
import 'migration_v4.dart';
import 'migration_v5.dart';
import 'migration_v6.dart';
import 'migration_v7.dart';

/// 数据库版本迁移注册表。
///
/// 规则（V3.3.1 起，**不可放松**）：
/// 1. 已发布的迁移脚本视为不可变历史：只能搬文件/改类名，不能改行为；
/// 2. 新增版本时递增 `AppConstants.databaseVersion`，并在此登记
///    `目标版本号 -> 脚本`，缺一条立即失败；
/// 3. 每个脚本都在 sqflite 提供的同一事务内执行，失败整体回滚；
/// 4. 缺失脚本**不允许 `continue` 跳过**：早期实现会跳过并把 user_version
///    提升到新版本，结果表结构还是旧的，后续写入报 `no such column`，
///    属于不可恢复的数据损坏。
class MigrationRegistry {
  MigrationRegistry._();

  /// 当前支持的最高版本（必须与 `AppConstants.databaseVersion` 一致）。
  static const int latestVersion = 7;

  static final Map<int, Future<void> Function(Database db)> _scripts =
      <int, Future<void> Function(Database db)>{
        2: MigrationV2.run,
        3: MigrationV3.run,
        4: MigrationV4.run,
        5: MigrationV5.run,
        6: MigrationV6.run,
        7: MigrationV7.run,
      };

  /// 已登记的迁移版本号（供启动自检与测试使用）。
  static List<int> get registeredVersions =>
      _scripts.keys.toList(growable: false)..sort();

  /// 逐版本执行迁移；缺少脚本时抛 [DatabaseVersionException]。
  static Future<void> run(
    Database db, {
    required int from,
    required int to,
  }) async {
    LoggerUtils.i('数据库迁移：v$from -> v$to');
    for (var version = from + 1; version <= to; version++) {
      final script = _scripts[version];
      if (script == null) {
        final error = DatabaseVersionException(
          reason: DatabaseVersionReason.missingMigration,
          fileVersion: from,
          codeVersion: to,
          message:
              '数据库升级缺少 v$version 的迁移脚本，已停止升级以保护现有数据。'
              '请安装完整版本后重试，或联系开发者。',
          detail:
              'missing migration script for version $version '
              '(from v$from to v$to)',
        );
        LoggerUtils.e(error.message, error: error);
        throw error;
      }
      LoggerUtils.i('执行迁移脚本 v$version');
      await script(db);
    }
  }
}
