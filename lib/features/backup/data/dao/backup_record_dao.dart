import 'package:sqflite/sqflite.dart';

import '../models/backup_record.dart';

/// 备份记录访问对象。
class BackupRecordDao {
  BackupRecordDao(this._db);

  final Database _db;

  static const String table = 'backup_records';

  Future<void> insert(BackupRecord record) async {
    await _db.insert(table, record.toMap());
  }

  Future<void> update(BackupRecord record) async {
    await _db.update(
      table,
      record.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[record.id],
    );
  }

  Future<List<BackupRecord>> recent({int limit = 20}) async {
    final rows = await _db.query(
      table,
      orderBy: 'started_at DESC',
      limit: limit,
    );
    return rows.map(BackupRecord.fromMap).toList(growable: false);
  }

  Future<BackupRecord?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BackupRecord.fromMap(rows.first);
  }
}
