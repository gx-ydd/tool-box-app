import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/hash_utils.dart';
import '../../../../core/utils/logger_utils.dart';
import 'x509_der_parser.dart';

/// 检测执行状态。
enum SslCheckStatus {
  success('success', '检测成功'),
  timeout('timeout', '连接超时'),
  dnsError('dns_error', '域名解析失败'),
  connectionError('connection_error', '连接失败'),
  tlsError('tls_error', 'TLS 握手失败'),
  cancelled('cancelled', '已取消'),
  unknownError('unknown_error', '未知错误');

  const SslCheckStatus(this.wire, this.label);

  final String wire;
  final String label;

  static SslCheckStatus fromWire(String? value) => SslCheckStatus.values
      .firstWhere((item) => item.wire == value, orElse: () => unknownError);
}

/// 证书时间状态。
enum CertificateValidity {
  valid('valid', '有效期内'),
  expired('expired', '已过期'),
  notYetValid('not_yet_valid', '尚未生效'),
  unknown('unknown', '未知');

  const CertificateValidity(this.wire, this.label);

  final String wire;
  final String label;

  static CertificateValidity fromWire(String? value) => CertificateValidity
      .values
      .firstWhere((item) => item.wire == value, orElse: () => unknown);
}

/// SSL 证书检测结果。
///
/// 注意：证书「在有效期内」不代表证书链可信、也不代表域名匹配，
/// 界面必须分别展示三种状态。
class SslCheckResult {
  const SslCheckResult({
    required this.hostname,
    required this.port,
    required this.status,
    required this.checkedAt,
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
    this.validity = CertificateValidity.unknown,
    this.elapsedMs,
    this.errorCode,
    this.errorMessage,
  });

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

  /// 域名匹配状态；`null` 表示未能判断。
  final bool? hostnameMatch;

  /// 证书链是否可信；`null` 表示未能判断。
  final bool? chainTrusted;

  /// TLS 版本；`null` 表示当前平台 API 无法获取。
  final String? tlsVersion;

  /// 可获取的证书链信息（JSON）；平台只能拿到叶子证书时仅包含一条。
  final String? certificateChainJson;

  final SslCheckStatus status;
  final CertificateValidity validity;
  final int? elapsedMs;
  final String? errorCode;
  final String? errorMessage;
  final DateTime checkedAt;

  bool get isSuccess => status == SslCheckStatus.success;

  /// 剩余有效天数（按自然日，已过期返回负数）。
  int? get remainingDays {
    final until = validUntil;
    if (until == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(until.year, until.month, until.day);
    return end.difference(today).inDays;
  }

  SslCheckResult copyWith({
    String? resolvedIp,
    SslCheckStatus? status,
    CertificateValidity? validity,
    int? elapsedMs,
    String? errorCode,
    String? errorMessage,
  }) {
    return SslCheckResult(
      hostname: hostname,
      port: port,
      resolvedIp: resolvedIp ?? this.resolvedIp,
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
      status: status ?? this.status,
      validity: validity ?? this.validity,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      checkedAt: checkedAt,
    );
  }
}

/// SSL/TLS 证书检测服务。
///
/// 安全约定：
/// - 不使用「全局关闭 TLS 校验」，只在**独立的诊断连接**上临时接受无效证书，
///   仅用于读取证书内容，不携带任何业务认证凭证；
/// - 严格连接与诊断连接分开执行，据此判断证书链是否可信；
/// - 平台无法获取的字段返回 `null`，界面显示「未知」。
class SslCheckerService {
  SslCheckerService({this.defaultTimeout = const Duration(seconds: 10)});

  final Duration defaultTimeout;

  bool _cancelled = false;
  Socket? _activeSocket;

  void cancel() {
    _cancelled = true;
    try {
      _activeSocket?.destroy();
    } on Object {
      // 忽略销毁异常。
    }
  }

  Future<SslCheckResult> check({
    required String hostname,
    int port = AppConstants.sslDefaultPort,
    Duration? timeout,
  }) async {
    final host = _normalizeHost(hostname);
    if (port < 1 || port > 65535) {
      throw const AppException(AppErrorType.validation, '端口需在 1 ~ 65535 之间');
    }
    _cancelled = false;
    final limit = timeout ?? defaultTimeout;
    final stopwatch = Stopwatch()..start();
    final checkedAt = DateTime.now();

    // 1) 域名解析
    String? resolvedIp;
    try {
      final addresses = await InternetAddress.lookup(host);
      if (addresses.isEmpty) {
        stopwatch.stop();
        return _failure(
          host: host,
          port: port,
          checkedAt: checkedAt,
          elapsedMs: stopwatch.elapsedMilliseconds,
          status: SslCheckStatus.dnsError,
          errorCode: 'empty_dns',
          errorMessage: '域名没有解析到任何地址',
        );
      }
      resolvedIp = addresses.first.address;
    } on SocketException catch (error) {
      stopwatch.stop();
      return _failure(
        host: host,
        port: port,
        checkedAt: checkedAt,
        elapsedMs: stopwatch.elapsedMilliseconds,
        status: SslCheckStatus.dnsError,
        errorCode: 'dns_lookup_failed',
        errorMessage: '域名解析失败：${error.message}',
      );
    }

    if (_cancelled) {
      stopwatch.stop();
      return _failure(
        host: host,
        port: port,
        resolvedIp: resolvedIp,
        checkedAt: checkedAt,
        elapsedMs: stopwatch.elapsedMilliseconds,
        status: SslCheckStatus.cancelled,
        errorCode: 'cancelled',
        errorMessage: '检测已取消',
      );
    }

    // 2) 严格连接（使用 SNI + 系统信任链）
    X509Certificate? certificate;
    var chainTrusted = false;
    try {
      final socket = await SecureSocket.connect(
        host,
        port,
        timeout: limit,
        onBadCertificate: null,
      ).timeout(limit);
      _activeSocket = socket;
      certificate = socket.peerCertificate;
      chainTrusted = true;
      socket.destroy();
    } on HandshakeException catch (error) {
      LoggerUtils.w('SSL 严格校验失败，转入诊断连接：${error.message}');
    } on TlsException catch (error) {
      LoggerUtils.w('SSL 握手异常：${error.message}');
    } on SocketException catch (error) {
      stopwatch.stop();
      return _failure(
        host: host,
        port: port,
        resolvedIp: resolvedIp,
        checkedAt: checkedAt,
        elapsedMs: stopwatch.elapsedMilliseconds,
        status: _isTimeout(error)
            ? SslCheckStatus.timeout
            : SslCheckStatus.connectionError,
        errorCode: _isTimeout(error) ? 'connect_timeout' : 'connect_failed',
        errorMessage:
            '无法连接 $host:$port：${error.osError?.message ?? error.message}',
      );
    } on TimeoutException {
      stopwatch.stop();
      return _failure(
        host: host,
        port: port,
        resolvedIp: resolvedIp,
        checkedAt: checkedAt,
        elapsedMs: stopwatch.elapsedMilliseconds,
        status: SslCheckStatus.timeout,
        errorCode: 'connect_timeout',
        errorMessage: '连接超时（${limit.inSeconds} 秒）',
      );
    } finally {
      _activeSocket = null;
    }

    // 3) 严格失败时使用独立诊断连接读取证书（不改动全局 TLS 校验）
    if (certificate == null) {
      try {
        final diagnostic = await SecureSocket.connect(
          host,
          port,
          timeout: limit,
          onBadCertificate: (cert) {
            certificate = cert;
            return true;
          },
        ).timeout(limit);
        _activeSocket = diagnostic;
        certificate ??= diagnostic.peerCertificate;
        diagnostic.destroy();
      } on Object catch (error) {
        stopwatch.stop();
        return _failure(
          host: host,
          port: port,
          resolvedIp: resolvedIp,
          checkedAt: checkedAt,
          elapsedMs: stopwatch.elapsedMilliseconds,
          status: _cancelled
              ? SslCheckStatus.cancelled
              : SslCheckStatus.tlsError,
          errorCode: _cancelled ? 'cancelled' : 'tls_handshake_failed',
          errorMessage: _cancelled ? '检测已取消' : 'TLS 握手失败：$error',
        );
      } finally {
        _activeSocket = null;
      }
    }

    stopwatch.stop();

    final cert = certificate;
    if (cert == null) {
      return _failure(
        host: host,
        port: port,
        resolvedIp: resolvedIp,
        checkedAt: checkedAt,
        elapsedMs: stopwatch.elapsedMilliseconds,
        status: SslCheckStatus.tlsError,
        errorCode: 'no_certificate',
        errorMessage: '目标服务未返回证书，可能不是 TLS 服务',
      );
    }

    final derInfo = X509DerParser.parse(cert.der);
    final subject = _tryRead(() => cert.subject);
    final issuer = _tryRead(() => cert.issuer);
    final commonName = _extractCommonName(subject);
    final sanList = derInfo.dnsNames;
    final validity = _validityOf(cert.startValidity, cert.endValidity);
    final fingerprint = HashUtils.sha256Hex(cert.der).toUpperCase();

    return SslCheckResult(
      hostname: host,
      port: port,
      resolvedIp: resolvedIp,
      subject: subject,
      commonName: commonName,
      issuer: issuer,
      serialNumber: derInfo.serialNumber,
      fingerprintSha256: fingerprint,
      sanList: sanList,
      validFrom: _tryReadDate(() => cert.startValidity),
      validUntil: _tryReadDate(() => cert.endValidity),
      hostnameMatch: _matchHostname(host, sanList, commonName),
      chainTrusted: chainTrusted,
      // dart:io 未暴露协商的 TLS 版本，按「未知」处理，不臆造。
      tlsVersion: null,
      certificateChainJson: jsonEncode(<Map<String, Object?>>[
        <String, Object?>{
          'order': 0,
          'subject': subject,
          'issuer': issuer,
          'fingerprint_sha256': fingerprint,
          'note': '当前平台仅暴露叶子证书，中间证书与根证书无法读取',
        },
      ]),
      status: SslCheckStatus.success,
      validity: validity,
      elapsedMs: stopwatch.elapsedMilliseconds,
      checkedAt: checkedAt,
    );
  }

  /// 计算 DER 的 SHA256（与 `X509Certificate.sha256` 等价，便于校验）。
  static String fingerprintOf(List<int> der) => HashUtils.sha256Hex(der);

  SslCheckResult _failure({
    required String host,
    required int port,
    required DateTime checkedAt,
    required SslCheckStatus status,
    required String errorCode,
    required String errorMessage,
    String? resolvedIp,
    int? elapsedMs,
  }) {
    return SslCheckResult(
      hostname: host,
      port: port,
      resolvedIp: resolvedIp,
      status: status,
      validity: CertificateValidity.unknown,
      elapsedMs: elapsedMs,
      errorCode: errorCode,
      errorMessage: errorMessage,
      checkedAt: checkedAt,
    );
  }

  String _normalizeHost(String input) {
    var text = input.trim();
    if (text.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入域名');
    }
    // 允许用户直接粘贴 https://example.com/path，自动提取主机名。
    if (text.contains('://')) {
      final uri = Uri.tryParse(text);
      text = uri?.host ?? text;
    }
    if (text.contains('/')) text = text.split('/').first;
    if (text.contains(':')) text = text.split(':').first;
    if (text.isEmpty) {
      throw const AppException(AppErrorType.validation, '无法从输入中解析出域名');
    }
    return text;
  }

  CertificateValidity _validityOf(DateTime from, DateTime until) {
    final now = DateTime.now();
    if (now.isBefore(from)) return CertificateValidity.notYetValid;
    if (now.isAfter(until)) return CertificateValidity.expired;
    return CertificateValidity.valid;
  }

  String? _extractCommonName(String? subject) {
    if (subject == null) return null;
    final match = RegExp(r'CN=([^,]+)').firstMatch(subject);
    final value = match?.group(1)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  /// 域名匹配（支持 `*.example.com` 通配符）。
  bool? _matchHostname(String host, List<String> sanList, String? commonName) {
    final candidates = sanList.isNotEmpty
        ? sanList
        : <String>[if (commonName != null) commonName.toLowerCase()];
    if (candidates.isEmpty) return null;
    final target = host.toLowerCase();
    for (final candidate in candidates) {
      if (candidate == target) return true;
      if (candidate.startsWith('*.')) {
        final suffix = candidate.substring(2);
        if (!target.endsWith('.$suffix')) continue;
        final prefix = target.substring(0, target.length - suffix.length - 1);
        if (prefix.isNotEmpty && !prefix.contains('.')) return true;
      }
    }
    return false;
  }

  bool _isTimeout(SocketException error) {
    final text = (error.osError?.message ?? error.message).toLowerCase();
    return text.contains('timed out') || text.contains('timeout');
  }

  String? _tryRead(String Function() reader) {
    try {
      final value = reader();
      return value.trim().isEmpty ? null : value;
    } on Object {
      return null;
    }
  }

  DateTime? _tryReadDate(DateTime Function() reader) {
    try {
      return reader();
    } on Object {
      return null;
    }
  }
}
