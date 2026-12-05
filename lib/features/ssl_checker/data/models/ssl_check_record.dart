import 'dart:convert';

import '../../../../core/utils/date_time_utils.dart';
import '../../domain/services/ssl_checker_service.dart';

/// SSL 检测记录。
class SslCheckRecord {
  const SslCheckRecord({
    required this.id,
    required this.hostname,
    required this.port,
    required this.checkStatus,
    required this.validityStatus,
    required this.checkedAt,
    this.assetId,
    this.resolvedIp,
    this.subject,
    this.commonName,
    this.issuer,
    this.serialNumber,
    this.fingerprintSha256,
    this.sanList = const <String>[],
    this.validFrom,
    this.validUntil,
    this.hostnameMatch,
    this.chainTrusted,
    this.tlsVersion,
    this.certificateChainJson,
    this.elapsedMs,
    this.errorCode,
    this.errorMessage,
  });

  final String id;
  final String? assetId;
  final String hostname;
  final int port;
  final String? resolvedIp;
  final String? subject;
  final String? commonName;
  final String? issuer;
  final String? serialNumber;
  final String? fingerprintSha256;
  final List<String> sanList;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool? hostnameMatch;
  final bool? chainTrusted;
  final String? tlsVersion;
  final String? certificateChainJson;
  final String checkStatus;
  final String validityStatus;
  final int? elapsedMs;
  final String? errorCode;
  final String? errorMessage;
  final DateTime checkedAt;

  factory SslCheckRecord.fromResult(
    SslCheckResult result, {
    required String id,
    String? assetId,
  }) {
    return SslCheckRecord(
      id: id,
      assetId: assetId,
      hostname: result.hostname,
      port: result.port,
      resolvedIp: result.resolvedIp,
      subject: result.subject,
      commonName: result.commonName,
      issuer: result.issuer,
      serialNumber: result.serialNumber,
      fingerprintSha256: result.fingerprintSha256,
      sanList: result.sanList,
      validFrom: result.validFrom,
      validUntil: result.validUntil,
      hostnameMatch: result.hostnameMatch,
      chainTrusted: result.chainTrusted,
      tlsVersion: result.tlsVersion,
      certificateChainJson: result.certificateChainJson,
      checkStatus: result.status.wire,
      validityStatus: result.validity.wire,
      elapsedMs: result.elapsedMs,
      errorCode: result.errorCode,
      errorMessage: result.errorMessage,
      checkedAt: result.checkedAt,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'asset_id': assetId,
    'hostname': hostname,
    'port': port,
    'resolved_ip': resolvedIp,
    'subject': subject,
    'common_name': commonName,
    'issuer': issuer,
    'serial_number': serialNumber,
    'fingerprint_sha256': fingerprintSha256,
    'san_json': jsonEncode(sanList),
    'valid_from': validFrom == null ? null : DateTimeUtils.toUtcMs(validFrom!),
    'valid_until': validUntil == null
        ? null
        : DateTimeUtils.toUtcMs(validUntil!),
    'hostname_match': hostnameMatch == null ? null : (hostnameMatch! ? 1 : 0),
    'chain_trusted': chainTrusted == null ? null : (chainTrusted! ? 1 : 0),
    'tls_version': tlsVersion,
    'certificate_chain_json': certificateChainJson,
    'check_status': checkStatus,
    'validity_status': validityStatus,
    'elapsed_ms': elapsedMs,
    'error_code': errorCode,
    'error_message': errorMessage,
    'checked_at': DateTimeUtils.toUtcMs(checkedAt),
  };

  factory SslCheckRecord.fromMap(Map<String, Object?> map) {
    return SslCheckRecord(
      id: map['id'] as String,
      assetId: map['asset_id'] as String?,
      hostname: (map['hostname'] as String?) ?? '',
      port: (map['port'] as int?) ?? 443,
      resolvedIp: map['resolved_ip'] as String?,
      subject: map['subject'] as String?,
      commonName: map['common_name'] as String?,
      issuer: map['issuer'] as String?,
      serialNumber: map['serial_number'] as String?,
      fingerprintSha256: map['fingerprint_sha256'] as String?,
      sanList: _decodeList(map['san_json'] as String?),
      validFrom: _date(map['valid_from']),
      validUntil: _date(map['valid_until']),
      hostnameMatch: _bool(map['hostname_match']),
      chainTrusted: _bool(map['chain_trusted']),
      tlsVersion: map['tls_version'] as String?,
      certificateChainJson: map['certificate_chain_json'] as String?,
      checkStatus: (map['check_status'] as String?) ?? 'unknown_error',
      validityStatus: (map['validity_status'] as String?) ?? 'unknown',
      elapsedMs: map['elapsed_ms'] as int?,
      errorCode: map['error_code'] as String?,
      errorMessage: map['error_message'] as String?,
      checkedAt: DateTimeUtils.fromUtcMs(map['checked_at'] as int),
    );
  }

  SslCheckResult toResult() => SslCheckResult(
    hostname: hostname,
    port: port,
    resolvedIp: resolvedIp,
    subject: subject,
    commonName: commonName,
    issuer: issuer,
    serialNumber: serialNumber,
    fingerprintSha256: fingerprintSha256,
    sanList: sanList,
    validFrom: validFrom,
    validUntil: validUntil,
    hostnameMatch: hostnameMatch,
    chainTrusted: chainTrusted,
    tlsVersion: tlsVersion,
    certificateChainJson: certificateChainJson,
    status: SslCheckStatus.fromWire(checkStatus),
    validity: CertificateValidity.fromWire(validityStatus),
    elapsedMs: elapsedMs,
    errorCode: errorCode,
    errorMessage: errorMessage,
    checkedAt: checkedAt,
  );

  static List<String> _decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((item) => '$item').toList(growable: false);
      }
    } on Object {
      return const <String>[];
    }
    return const <String>[];
  }

  static DateTime? _date(Object? value) =>
      value is int ? DateTimeUtils.fromUtcMs(value) : null;

  static bool? _bool(Object? value) {
    if (value is int) return value == 1;
    if (value is bool) return value;
    return null;
  }
}
