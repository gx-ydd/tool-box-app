import 'package:sqflite/sqflite.dart';

import '../models/ssl_check_record.dart';

/// SSL 检测记录访问对象。
class SslRecordDao {
  SslRecordDao(this._db);

  final Database _db;

  static const String table = 'ssl_check_records';

  Future<void> insert(SslCheckRecord record) async {
    await _db.insert(table, record.toMap());
  }

  Future<SslCheckRecord?> findById(String id) async {
    final rows = await _db.query(
      table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SslCheckRecord.fromMap(rows.first);
  }

  /// 某域名端口的检测历史（时间倒序）。
  Future<List<SslCheckRecord>> listByHost(
    String hostname,
    int port, {
    int limit = 20,
  }) async {
    final rows = await _db.query(
      table,
      where: 'hostname = ? AND port = ?',
      whereArgs: <Object?>[hostname, port],
      orderBy: 'checked_at DESC',
      limit: limit,
    );
    return rows.map(SslCheckRecord.fromMap).toList(growable: false);
  }

  Future<List<SslCheckRecord>> listByAsset(
    String assetId, {
    int limit = 20,
  }) async {
    final rows = await _db.query(
      table,
      where: 'asset_id = ?',
      whereArgs: <Object?>[assetId],
      orderBy: 'checked_at DESC',
      limit: limit,
    );
    return rows.map(SslCheckRecord.fromMap).toList(growable: false);
  }

  Future<List<SslCheckRecord>> recent({int limit = 20}) async {
    final rows = await _db.query(
      table,
      orderBy: 'checked_at DESC',
      limit: limit,
    );
    return rows.map(SslCheckRecord.fromMap).toList(growable: false);
  }

  Future<SslCheckRecord?> latestForHost(String hostname, int port) async {
    final rows = await _db.query(
      table,
      where: 'hostname = ? AND port = ? AND check_status = ?',
      whereArgs: <Object?>[hostname, port, 'success'],
      orderBy: 'checked_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SslCheckRecord.fromMap(rows.first);
  }

  Future<void> linkAsset({
    required String recordId,
    required String assetId,
  }) async {
    await _db.update(
      table,
      <String, Object?>{'asset_id': assetId},
      where: 'id = ?',
      whereArgs: <Object?>[recordId],
    );
  }

  Future<void> deleteOlderThan(DateTime before) async {
    await _db.delete(
      table,
      where: 'checked_at < ?',
      whereArgs: <Object?>[before.toUtc().millisecondsSinceEpoch],
    );
  }
}
