# AGENTS.md（数据库专用）

> 全局规则见根目录 `AGENTS.md`。

## 文件职责

```text
core/database/
├── app_database.dart            打开/关闭 + 三条回调装配（不写 DDL）
├── schema/
│   ├── latest_schema.dart       全新安装的完整结构
│   └── asset_schema.dart        资产三张表共享 DDL
├── migrations/
│   ├── migration_registry.dart  版本 → 脚本登记
│   └── migration_v2..v7.dart    历史迁移（不可改行为）
├── schema_v5.dart / schema_v6.dart / schema_v7.dart  既有版本结构
```

## 修改结构的标准动作

1. `AppConstants.databaseVersion` +1；
2. 新增 `migration_vN.dart`（`run(Database db)`，幂等，只增不删）；
3. `MigrationRegistry` 登记 + 更新 `latestVersion`；
4. `LatestSchema` 同步；
5. `BusinessBackupPolicy` 归类新表；
6. 补迁移测试（v1→最新 + 该版本专项）。

## 不可做

- 已知版本降级时删库（只允许拒绝打开）；
- 缺脚本时 `continue` 跳过（必须抛 `DatabaseVersionException`）；
- 修改已发布迁移脚本的行为；
- 在 `onCreate` 里执行历史迁移脚本（新装路径必须等价于迁移结果）；
- 页面/Service 自行 `openDatabase`。

## 事务与连接

- 全应用只有一个 `AppDatabase`（`appDatabaseProvider`，由 `main()` 注入）；
- 事务用 `database.db.transaction`，不要嵌套开新连接；
- 外键在 `onConfigure` 中 `PRAGMA foreign_keys = ON`。

## 改代码后必跑

```bash
flutter test test/database_migration_test.dart test/schema_v5_migration_test.dart \
  test/schema_v6_migration_test.dart test/asset_migration_test.dart \
  test/database_version_guard_test.dart test/business_backup_restore_test.dart
```
