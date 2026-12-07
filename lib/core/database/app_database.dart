import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';
import 'migrations/migration_registry.dart';
import 'schema/latest_schema.dart';
import 'schema_v5.dart';

/// SQLite 数据库访问入口。
///
/// 只负责「打开/关闭」与三条回调的装配，具体结构见：
/// - `schema/latest_schema.dart`：全新安装的完整表结构；
/// - `schema/asset_schema.dart`：资产三张表的共享 DDL；
/// - `migrations/`：v2 ~ v7 迁移脚本与注册表。
///
/// 任何模块都不得自行 `openDatabase`；实例由 `main()` 注入
/// `appDatabaseProvider`（见 `database_providers.dart`）。
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = AppConstants.databaseVersion;

  /// 打开数据库。
  ///
  /// [factory] 与 [path] 仅用于测试注入（如 `sqflite_common_ffi`）。
  /// [version] 仅用于测试「版本不兼容」场景，正式运行始终使用
  /// [AppDatabase.schemaVersion]。
  ///
  /// 版本策略（V3.3.1 起）：
  /// - 升级：逐版本执行迁移脚本，缺脚本立即失败，由 sqflite 事务整体回滚；
  /// - 降级：**拒绝打开**，绝不删除数据库。用户降级安装旧版本时，
  ///   必须看到明确提示并保留全部数据，升级回新版本后可继续使用。
  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
    int? version,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? await _defaultPath();
    final targetVersion = version ?? schemaVersion;

    final database = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: targetVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await LatestSchema.create(db);
          await LatestSchema.seedBuiltinCategories(db);
          await SchemaV5.seed(db);
          await KnowledgeFts.ensure(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await MigrationRegistry.run(db, from: oldVersion, to: newVersion);
        },
        onDowngrade: (db, oldVersion, newVersion) async {
          // 保留原数据库：只抛错，不执行任何删除/重建操作。
          // sqflite 会在事务中调用本回调，抛错后事务回滚、版本号保持不变。
          final error = DatabaseVersionException(
            reason: DatabaseVersionReason.downgrade,
            fileVersion: oldVersion,
            codeVersion: newVersion,
            message:
                '数据库版本（v$oldVersion）高于当前应用版本（v$newVersion），'
                '为避免数据丢失已停止打开。请安装最新版本后重试。',
            detail:
                'downgrade refused: file=v$oldVersion code=v$newVersion path=$dbPath',
          );
          LoggerUtils.e(error.message, error: error);
          throw error;
        },
      ),
    );

    LoggerUtils.i('数据库已打开：$dbPath (v$targetVersion)');
    return AppDatabase._(database);
  }

  static Future<String> _defaultPath() async {
    final directory = await getApplicationDocumentsDirectory();
    return p.join(directory.path, AppConstants.databaseName);
  }

  Future<void> close() async {
    await db.close();
  }
}
