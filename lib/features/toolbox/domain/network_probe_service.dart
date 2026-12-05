import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/security/sensitive_data_guard.dart';

/// TCP 连通性检测结果。
class TcpProbeResult {
  const TcpProbeResult({
    required this.success,
    required this.elapsedMs,
    this.remoteAddress,
    this.errorMessage,
  });

  final bool success;
  final int elapsedMs;
  final String? remoteAddress;
  final String? errorMessage;
}

/// HTTP 检测结果。
class HttpProbeResult {
  const HttpProbeResult({
    required this.elapsedMs,
    this.statusCode,
    this.headers = const <String, String>{},
    this.redirects = const <String>[],
    this.tlsVerified,
    this.bodyBytes = 0,
    this.errorMessage,
  });

  final int elapsedMs;
  final int? statusCode;
  final Map<String, String> headers;

  /// 重定向链（最多 5 跳）。
  final List<String> redirects;

  /// TLS 校验是否通过；非 HTTPS 时为 `null`。
  final bool? tlsVerified;
  final int bodyBytes;
  final String? errorMessage;

  bool get isSuccess => errorMessage == null && statusCode != null;
}

/// 网络诊断：TCP 端口连通性、HTTP 状态检测。
///
/// 约定：
/// - 不实现大规模端口扫描，只做用户指定目标的单次连接；
/// - 不发送任何认证凭据，响应头中的敏感字段必须脱敏；
/// - 超时与请求取消都由调用方传入的超时控制。
class NetworkProbeService {
  NetworkProbeService({this.defaultTimeout = const Duration(seconds: 10)});

  final Duration defaultTimeout;

  Future<TcpProbeResult> tcpConnect({
    required String host,
    required int port,
    Duration? timeout,
  }) async {
    final target = _validateHost(host);
    _validatePort(port);
    final limit = timeout ?? defaultTimeout;
    final stopwatch = Stopwatch()..start();
    Socket? socket;
    try {
      socket = await Socket.connect(target, port, timeout: limit);
      stopwatch.stop();
      final remote = socket.remoteAddress.address;
      return TcpProbeResult(
        success: true,
        elapsedMs: stopwatch.elapsedMilliseconds,
        remoteAddress: remote,
      );
    } on SocketException catch (error) {
      stopwatch.stop();
      return TcpProbeResult(
        success: false,
        elapsedMs: stopwatch.elapsedMilliseconds,
        errorMessage: _describeSocketError(error, target, port),
      );
    } on TimeoutException {
      stopwatch.stop();
      return TcpProbeResult(
        success: false,
        elapsedMs: stopwatch.elapsedMilliseconds,
        errorMessage: '连接超时（${limit.inSeconds} 秒），目标端口可能被防火墙拦截',
      );
    } finally {
      try {
        socket?.destroy();
      } on Object {
        // 忽略销毁异常。
      }
    }
  }

  Future<HttpProbeResult> httpProbe({
    required String url,
    String method = 'GET',
    Duration? timeout,
    bool followRedirects = true,
  }) async {
    final normalizedUrl = _normalizeUrl(url);
    final upperMethod = method.toUpperCase();
    if (upperMethod != 'GET' && upperMethod != 'HEAD') {
      throw const AppException(AppErrorType.validation, '仅支持 GET 与 HEAD 方法');
    }
    final limit = timeout ?? defaultTimeout;
    final client = HttpClient()
      ..connectionTimeout = limit
      ..userAgent = 'zodiac-ops/3.2.0 (+local diagnostic)';

    final stopwatch = Stopwatch()..start();
    final redirects = <String>[];
    var current = Uri.parse(normalizedUrl);
    var tlsVerified = current.scheme == 'https' ? true : null;

    try {
      for (var hop = 0; hop <= 5; hop++) {
        final request = await client
            .openUrl(upperMethod, current)
            .timeout(limit);
        request.followRedirects = false;
        final response = await request.close().timeout(limit);
        final status = response.statusCode;
        final location = response.headers.value(HttpHeaders.locationHeader);

        if (followRedirects &&
            location != null &&
            status >= 300 &&
            status < 400 &&
            hop < 5) {
          final next = current.resolve(location);
          redirects.add('${current.toString()} → ${next.toString()}');
          current = next;
          if (current.scheme == 'https' && tlsVerified == null) {
            tlsVerified = true;
          }
          await response.drain<void>();
          continue;
        }

        var bytes = 0;
        if (upperMethod == 'GET') {
          await for (final chunk in response.timeout(limit)) {
            bytes += chunk.length;
            if (bytes >= 32 * 1024) break;
          }
        } else {
          await response.drain<void>();
        }
        stopwatch.stop();

        return HttpProbeResult(
          elapsedMs: stopwatch.elapsedMilliseconds,
          statusCode: status,
          headers: SensitiveDataGuard.redactHeaders(<String, String>{
            for (final name in _headerNames(response.headers))
              name: response.headers.value(name) ?? '',
          }),
          redirects: redirects,
          tlsVerified: tlsVerified,
          bodyBytes: bytes,
        );
      }
      stopwatch.stop();
      return HttpProbeResult(
        elapsedMs: stopwatch.elapsedMilliseconds,
        redirects: redirects,
        tlsVerified: tlsVerified,
        errorMessage: '重定向次数超过 5 次，已停止跟踪',
      );
    } on HandshakeException catch (error) {
      stopwatch.stop();
      return HttpProbeResult(
        elapsedMs: stopwatch.elapsedMilliseconds,
        redirects: redirects,
        tlsVerified: false,
        errorMessage: 'TLS 证书校验失败：${error.message}',
      );
    } on TimeoutException {
      stopwatch.stop();
      return HttpProbeResult(
        elapsedMs: stopwatch.elapsedMilliseconds,
        redirects: redirects,
        tlsVerified: tlsVerified,
        errorMessage: '请求超时（${limit.inSeconds} 秒）',
      );
    } on SocketException catch (error) {
      stopwatch.stop();
      return HttpProbeResult(
        elapsedMs: stopwatch.elapsedMilliseconds,
        redirects: redirects,
        tlsVerified: tlsVerified,
        errorMessage: '无法连接目标：${error.message}',
      );
    } on Object catch (error) {
      stopwatch.stop();
      return HttpProbeResult(
        elapsedMs: stopwatch.elapsedMilliseconds,
        redirects: redirects,
        tlsVerified: tlsVerified,
        errorMessage: '请求失败：$error',
      );
    } finally {
      client.close(force: true);
    }
  }

  Iterable<String> _headerNames(HttpHeaders headers) {
    final names = <String>[];
    headers.forEach((name, values) => names.add(name));
    return names;
  }

  String _validateHost(String host) {
    final trimmed = host.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入目标地址');
    }
    if (trimmed.length > 253) {
      throw const AppException(AppErrorType.validation, '目标地址过长');
    }
    return trimmed;
  }

  void _validatePort(int port) {
    if (port < 1 || port > 65535) {
      throw const AppException(AppErrorType.validation, '端口需在 1 ~ 65535 之间');
    }
  }

  String _normalizeUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入 URL');
    }
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || !uri.hasAuthority) {
      throw const AppException(AppErrorType.validation, 'URL 格式不正确');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw const AppException(AppErrorType.validation, '仅支持 http / https');
    }
    return withScheme;
  }

  String _describeSocketError(SocketException error, String host, int port) {
    final osMessage = error.osError?.message ?? error.message;
    final text = osMessage.toLowerCase();
    if (text.contains('refused')) {
      return '连接被拒绝，端口 $port 未开放或服务未启动';
    }
    if (text.contains('unreachable') || text.contains('no route')) {
      return '网络不可达，请检查目标地址与本地网络';
    }
    if (text.contains('timed out')) {
      return '连接超时，可能存在防火墙拦截';
    }
    if (text.contains('failed host lookup') ||
        text.contains('name or service not known')) {
      return '域名解析失败，请检查域名或 DNS 设置';
    }
    return '连接失败：$osMessage';
  }

  /// 供日志/记录使用的脱敏目标。
  static String redactTarget(String raw) => SensitiveDataGuard.redactUrl(raw);

  static String encodeSummary(Map<String, Object?> summary) =>
      jsonEncode(summary);
}
