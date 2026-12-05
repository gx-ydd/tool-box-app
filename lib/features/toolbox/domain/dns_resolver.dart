import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../../../core/exceptions/app_exception.dart';

/// DNS 查询类型。
enum DnsRecordType {
  a('A', 1),
  ns('NS', 2),
  cname('CNAME', 5),
  mx('MX', 15),
  txt('TXT', 16),
  aaaa('AAAA', 28);

  const DnsRecordType(this.label, this.code);

  final String label;
  final int code;

  static DnsRecordType fromCode(int code) => DnsRecordType.values.firstWhere(
    (item) => item.code == code,
    orElse: () => a,
  );
}

/// 单条 DNS 记录。
class DnsRecord {
  const DnsRecord({
    required this.type,
    required this.value,
    required this.ttlSeconds,
    this.priority,
  });

  final DnsRecordType type;
  final String value;
  final int ttlSeconds;

  /// MX 优先级。
  final int? priority;

  String get display => priority == null ? value : '$priority  $value';
}

/// DNS 查询结果。
class DnsQueryResult {
  const DnsQueryResult({
    required this.domain,
    required this.type,
    required this.server,
    required this.records,
    required this.elapsedMs,
    this.truncated = false,
    this.errorMessage,
  });

  final String domain;
  final DnsRecordType type;

  /// 实际使用的 DNS 服务端（便于用户判断解析来源）。
  final String server;

  final List<DnsRecord> records;
  final int elapsedMs;
  final bool truncated;
  final String? errorMessage;

  bool get isSuccess => errorMessage == null;

  bool get isEmpty => records.isEmpty;
}

/// 轻量 DNS 解析器（UDP 53，标准查询）。
///
/// 只实现 A / AAAA / CNAME / MX / TXT / NS 六种常用记录；
/// 明确展示实际使用的 DNS 服务端，避免「看起来解析成功但来源不明」。
class DnsResolver {
  DnsResolver({
    this.defaultServer = '223.5.5.5',
    this.timeout = const Duration(seconds: 5),
  });

  final String defaultServer;
  final Duration timeout;

  /// 自定义服务端留空时使用默认服务端。
  Future<DnsQueryResult> resolve({
    required String domain,
    DnsRecordType type = DnsRecordType.a,
    String? server,
  }) async {
    final target = domain.trim();
    if (target.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入需要查询的域名');
    }
    if (target.length > 253) {
      throw const AppException(AppErrorType.validation, '域名长度过长');
    }
    final serverText = (server?.trim().isEmpty ?? true)
        ? defaultServer
        : server!.trim();
    final stopwatch = Stopwatch()..start();

    final id = Random.secure().nextInt(0xFFFF);
    final packet = _buildQuery(id, target, type);

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = false;
      final response = Completer<Uint8List>();
      final subscription = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket!.receive();
        if (datagram == null) return;
        if (datagram.data.length < 12) return;
        final responseId = (datagram.data[0] << 8) | datagram.data[1];
        if (responseId != id) return;
        if (!response.isCompleted) response.complete(datagram.data);
      });

      socket.send(packet, InternetAddress(serverText), 53);
      final data = await response.future.timeout(
        timeout,
        onTimeout: () => throw TimeoutException('DNS 查询超时'),
      );
      await subscription.cancel();
      stopwatch.stop();

      final parsed = _parseResponse(data, target, type);
      return DnsQueryResult(
        domain: target,
        type: type,
        server: serverText,
        records: parsed.records,
        elapsedMs: stopwatch.elapsedMilliseconds,
        truncated: parsed.truncated,
        errorMessage: parsed.errorMessage,
      );
    } on TimeoutException {
      stopwatch.stop();
      throw AppException(
        AppErrorType.timeout,
        'DNS 查询超时（${timeout.inSeconds} 秒），请检查网络或更换 DNS 服务端',
      );
    } on SocketException catch (error) {
      stopwatch.stop();
      throw AppException(
        AppErrorType.network,
        '无法连接 DNS 服务端 $serverText：${error.message}',
      );
    } on AppException {
      rethrow;
    } on Object catch (error) {
      stopwatch.stop();
      throw AppException(AppErrorType.unknown, 'DNS 查询失败：$error');
    } finally {
      socket?.close();
    }
  }

  /// 系统解析（A/AAAA），作为 UDP 失败时的兜底能力。
  Future<List<String>> systemLookup(String domain) async {
    try {
      final addresses = await InternetAddress.lookup(domain.trim());
      return addresses.map((item) => item.address).toList(growable: false);
    } on Object {
      return const <String>[];
    }
  }

  // ------------------------------------------------------------ DNS 报文

  Uint8List _buildQuery(int id, String domain, DnsRecordType type) {
    final builder = BytesBuilder();
    builder.add(<int>[id >> 8, id & 0xFF, 0x01, 0x00]);
    builder.add(<int>[0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]);
    for (final label in domain.split('.')) {
      final bytes = Uint8List.fromList(label.codeUnits);
      if (bytes.length > 63) {
        throw const AppException(AppErrorType.validation, '域名单段长度不能超过 63 字节');
      }
      builder.add(<int>[bytes.length]);
      builder.add(bytes);
    }
    builder.add(<int>[0x00, type.code >> 8, type.code & 0xFF, 0x00, 0x01]);
    return builder.toBytes();
  }

  ({List<DnsRecord> records, bool truncated, String? errorMessage})
  _parseResponse(Uint8List data, String domain, DnsRecordType type) {
    if (data.length < 12) {
      return (
        records: const <DnsRecord>[],
        truncated: false,
        errorMessage: '响应报文过短',
      );
    }
    final flags = (data[2] << 8) | data[3];
    final rcode = flags & 0x0F;
    final truncated = (flags & 0x0200) != 0;
    final answerCount = (data[6] << 8) | data[7];

    if (rcode != 0) {
      return (
        records: const <DnsRecord>[],
        truncated: truncated,
        errorMessage: _rcodeMessage(rcode),
      );
    }

    var offset = 12;
    // 跳过问题段
    final questionCount = (data[4] << 8) | data[5];
    for (var i = 0; i < questionCount; i++) {
      final skip = _skipName(data, offset);
      if (skip < 0) {
        return (
          records: const <DnsRecord>[],
          truncated: truncated,
          errorMessage: '响应报文格式错误',
        );
      }
      offset = skip + 4;
    }

    final records = <DnsRecord>[];
    for (var i = 0; i < answerCount; i++) {
      final nameResult = _readName(data, offset);
      if (nameResult == null) break;
      offset = nameResult.nextOffset;
      if (offset + 10 > data.length) break;
      final recordType = (data[offset] << 8) | data[offset + 1];
      final ttl =
          (data[offset + 4] << 24) |
          (data[offset + 5] << 16) |
          (data[offset + 6] << 8) |
          data[offset + 7];
      final length = (data[offset + 8] << 8) | data[offset + 9];
      offset += 10;
      if (offset + length > data.length) break;
      final rdata = data.sublist(offset, offset + length);
      offset += length;

      final record = _buildRecord(recordType, rdata, ttl, nameResult.name);
      if (record != null && record.type == type) {
        records.add(record);
      }
    }

    return (records: records, truncated: truncated, errorMessage: null);
  }

  DnsRecord? _buildRecord(int typeCode, Uint8List rdata, int ttl, String name) {
    final type = DnsRecordType.fromCode(typeCode);
    switch (type) {
      case DnsRecordType.a:
        if (rdata.length != 4) return null;
        return DnsRecord(type: type, value: rdata.join('.'), ttlSeconds: ttl);
      case DnsRecordType.aaaa:
        if (rdata.length != 16) return null;
        return DnsRecord(
          type: type,
          value: _formatIpv6(rdata),
          ttlSeconds: ttl,
        );
      case DnsRecordType.cname:
      case DnsRecordType.ns:
        final parsed = _readName(rdata, 0);
        if (parsed == null) return null;
        return DnsRecord(type: type, value: parsed.name, ttlSeconds: ttl);
      case DnsRecordType.mx:
        if (rdata.length < 3) return null;
        final priority = (rdata[0] << 8) | rdata[1];
        final parsed = _readName(rdata, 2);
        if (parsed == null) return null;
        return DnsRecord(
          type: type,
          value: parsed.name,
          priority: priority,
          ttlSeconds: ttl,
        );
      case DnsRecordType.txt:
        final texts = <String>[];
        var index = 0;
        while (index < rdata.length) {
          final length = rdata[index];
          index++;
          if (index + length > rdata.length) break;
          texts.add(String.fromCharCodes(rdata.sublist(index, index + length)));
          index += length;
        }
        return DnsRecord(type: type, value: texts.join(' '), ttlSeconds: ttl);
    }
  }

  int _skipName(Uint8List data, int offset) {
    var cursor = offset;
    while (cursor < data.length) {
      final length = data[cursor];
      if (length == 0) return cursor + 1;
      if ((length & 0xC0) == 0xC0) return cursor + 2;
      cursor += length + 1;
    }
    return -1;
  }

  ({String name, int nextOffset})? _readName(Uint8List data, int offset) {
    final labels = <String>[];
    var cursor = offset;
    var nextOffset = -1;
    var hops = 0;
    while (cursor < data.length) {
      if (hops++ > 20) break;
      final length = data[cursor];
      if (length == 0) {
        cursor += 1;
        if (nextOffset < 0) nextOffset = cursor;
        break;
      }
      if ((length & 0xC0) == 0xC0) {
        if (cursor + 1 >= data.length) return null;
        final pointer = ((length & 0x3F) << 8) | data[cursor + 1];
        if (nextOffset < 0) nextOffset = cursor + 2;
        cursor = pointer;
        continue;
      }
      if (cursor + 1 + length > data.length) return null;
      labels.add(
        String.fromCharCodes(data.sublist(cursor + 1, cursor + 1 + length)),
      );
      cursor += length + 1;
    }
    if (nextOffset < 0) nextOffset = cursor;
    return (name: labels.join('.'), nextOffset: nextOffset);
  }

  String _formatIpv6(Uint8List bytes) {
    final groups = <String>[];
    for (var i = 0; i < 16; i += 2) {
      groups.add(
        ((bytes[i] << 8) | bytes[i + 1]).toRadixString(16).padLeft(4, '0'),
      );
    }
    return groups.join(':');
  }

  String _rcodeMessage(int rcode) {
    switch (rcode) {
      case 1:
        return '查询格式错误（FormErr）';
      case 2:
        return 'DNS 服务端内部错误（ServFail）';
      case 3:
        return '域名不存在（NXDOMAIN），请检查域名拼写';
      case 4:
        return '服务端不支持该查询类型（NotImp）';
      case 5:
        return '服务端拒绝查询（Refused）';
      default:
        return 'DNS 查询失败，返回码 $rcode';
    }
  }
}
