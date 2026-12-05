import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/dns_resolver.dart';
import '../../domain/network_probe_service.dart';
import '../../domain/subnet_calculator.dart';
import '../widgets/tool_widgets.dart';

// ---------------------------------------------------------------- DNS

/// DNS 查询（A / AAAA / CNAME / MX / TXT / NS）。
class DnsToolPage extends ConsumerStatefulWidget {
  const DnsToolPage({super.key});

  @override
  ConsumerState<DnsToolPage> createState() => _DnsToolPageState();
}

class _DnsToolPageState extends ConsumerState<DnsToolPage> {
  final TextEditingController _domain = TextEditingController();
  final TextEditingController _server = TextEditingController(
    text: '223.5.5.5',
  );
  DnsRecordType _type = DnsRecordType.a;
  DnsQueryResult? _result;
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _domain.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _query() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(dnsResolverProvider)
          .resolve(domain: _domain.text, type: _type, server: _server.text);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
        _error = result.errorMessage;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
        _result = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ToolPageScaffold(
      title: 'DNS 查询',
      subtitle: '标准 UDP 53 查询，会显示实际使用的 DNS 服务端',
      children: <Widget>[
        ToolField(
          controller: _domain,
          label: '域名',
          hint: 'example.com',
          onSubmitted: (_) => _query(),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolField(
          controller: _server,
          label: 'DNS 服务端',
          hint: '223.5.5.5',
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          children: <Widget>[
            for (final type in DnsRecordType.values)
              ChoiceChip(
                label: Text(type.label),
                selected: _type == type,
                onSelected: (_) => setState(() => _type = type),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: _loading ? null : _query,
          child: Text(_loading ? '查询中…' : '查询'),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: LinearProgressIndicator(),
          ),
        const SizedBox(height: AppSpacing.md),
        if (_error != null) ToolErrorBanner(message: _error!),
        if (_result != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        '${_result!.records.length} 条记录',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const Spacer(),
                      Text(
                        '服务端 ${_result!.server} · ${_result!.elapsedMs}ms',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if (_result!.truncated)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.sm),
                      child: Text('响应被截断（TC=1），结果可能不完整'),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_result!.records.isEmpty)
                    const Text('该类型没有查询到记录')
                  else
                    for (final record in _result!.records)
                      ToolResultRow(
                        label: record.type.label,
                        value: '${record.display}  (TTL ${record.ttlSeconds}s)',
                        copyable: true,
                      ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- TCP

/// TCP 端口连通性检测（单次连接，不做端口扫描）。
class TcpProbePage extends ConsumerStatefulWidget {
  const TcpProbePage({super.key});

  @override
  ConsumerState<TcpProbePage> createState() => _TcpProbePageState();
}

class _TcpProbePageState extends ConsumerState<TcpProbePage> {
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port = TextEditingController(text: '443');
  TcpProbeResult? _result;
  bool _loading = false;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _probe() async {
    FocusScope.of(context).unfocus();
    final port = int.tryParse(_port.text.trim());
    if (port == null) {
      showAppSnack(context, '端口必须是数字', isError: true);
      return;
    }
    setState(() {
      _loading = true;
      _result = null;
    });
    try {
      final result = await ref
          .read(networkProbeServiceProvider)
          .tcpConnect(host: _host.text, port: port);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final theme = Theme.of(context);
    return ToolPageScaffold(
      title: 'TCP 端口检测',
      subtitle: '仅检测单个指定端口，不提供批量端口扫描',
      children: <Widget>[
        ToolField(
          controller: _host,
          label: '目标地址',
          hint: 'example.com 或 10.0.0.1',
          onSubmitted: (_) => _probe(),
        ),
        const SizedBox(height: AppSpacing.md),
        ToolField(
          controller: _port,
          label: '端口',
          hint: '443',
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          onPressed: _loading ? null : _probe,
          child: Text(_loading ? '检测中…' : '检测连通性'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (result != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        result.success
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        color: result.success
                            ? Colors.green
                            : theme.colorScheme.error,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        result.success ? '连接成功' : '连接失败',
                        style: theme.textTheme.titleSmall,
                      ),
                      const Spacer(),
                      Text('${result.elapsedMs} ms'),
                    ],
                  ),
                  if (result.remoteAddress != null)
                    ToolResultRow(label: '远端地址', value: result.remoteAddress!),
                  if (result.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: SelectableText(
                        result.errorMessage!,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- HTTP

/// HTTP 状态检测（GET / HEAD）。
class HttpProbePage extends ConsumerStatefulWidget {
  const HttpProbePage({super.key});

  @override
  ConsumerState<HttpProbePage> createState() => _HttpProbePageState();
}

class _HttpProbePageState extends ConsumerState<HttpProbePage> {
  final TextEditingController _url = TextEditingController();
  String _method = 'GET';
  bool _followRedirects = true;
  HttpProbeResult? _result;
  bool _loading = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _probe() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _result = null;
    });
    try {
      final result = await ref
          .read(networkProbeServiceProvider)
          .httpProbe(
            url: _url.text,
            method: _method,
            followRedirects: _followRedirects,
          );
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    return ToolPageScaffold(
      title: 'HTTP 状态检测',
      subtitle: '响应头中的 Authorization / Cookie 等字段会自动脱敏',
      children: <Widget>[
        ToolField(
          controller: _url,
          label: 'URL',
          hint: 'https://example.com',
          keyboardType: TextInputType.url,
          onSubmitted: (_) => _probe(),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            Expanded(
              child: SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment(value: 'GET', label: Text('GET')),
                  ButtonSegment(value: 'HEAD', label: Text('HEAD')),
                ],
                selected: <String>{_method},
                showSelectedIcon: false,
                onSelectionChanged: (value) =>
                    setState(() => _method = value.first),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('跟随重定向'),
          subtitle: const Text('最多跟随 5 次'),
          value: _followRedirects,
          onChanged: (value) => setState(() => _followRedirects = value),
        ),
        FilledButton(
          onPressed: _loading ? null : _probe,
          child: Text(_loading ? '请求中…' : '发起检测'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (result != null) ...<Widget>[
          if (result.errorMessage != null)
            ToolErrorBanner(message: result.errorMessage!)
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          'HTTP ${result.statusCode}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: (result.statusCode ?? 0) >= 400
                                ? theme.colorScheme.error
                                : null,
                          ),
                        ),
                        const Spacer(),
                        Text('${result.elapsedMs} ms'),
                      ],
                    ),
                    if (result.tlsVerified != null)
                      ToolResultRow(
                        label: 'TLS 校验',
                        value: result.tlsVerified! ? '通过' : '失败',
                        valueColor: result.tlsVerified!
                            ? null
                            : theme.colorScheme.error,
                      ),
                    ToolResultRow(
                      label: '读取字节',
                      value: '${result.bodyBytes} B',
                    ),
                  ],
                ),
              ),
            ),
          if (result.redirects.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ToolSectionLabel('重定向链'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final item in result.redirects)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: SelectableText(
                          item,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (result.headers.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ToolSectionLabel('响应头'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  children: <Widget>[
                    for (final entry in result.headers.entries)
                      ToolResultRow(
                        label: entry.key,
                        value: entry.value,
                        copyable: true,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- 子网

/// IPv4 子网计算。
class SubnetToolPage extends StatefulWidget {
  const SubnetToolPage({super.key});

  @override
  State<SubnetToolPage> createState() => _SubnetToolPageState();
}

class _SubnetToolPageState extends State<SubnetToolPage> {
  final TextEditingController _input = TextEditingController(
    text: '192.168.1.10/24',
  );
  SubnetResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _calculate();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _calculate() {
    try {
      final result = SubnetCalculator.parse(_input.text);
      setState(() {
        _result = result;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _result = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final theme = Theme.of(context);
    return ToolPageScaffold(
      title: 'IP 子网计算',
      subtitle: '/31 按点对点链路处理（两个地址均可用），/32 表示单个主机',
      children: <Widget>[
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolField(
          controller: _input,
          label: 'IPv4 地址 / CIDR',
          hint: '192.168.1.10/24',
          onSubmitted: (_) => _calculate(),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: _calculate, child: const Text('计算')),
        const SizedBox(height: AppSpacing.md),
        if (result != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  ToolResultRow(label: '地址', value: result.address),
                  ToolResultRow(label: '前缀', value: '/${result.prefixLength}'),
                  ToolResultRow(
                    label: '子网掩码',
                    value: result.mask,
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '网络地址',
                    value: result.networkAddress,
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '广播地址',
                    value: result.broadcastAddress,
                    copyable: true,
                  ),
                  ToolResultRow(
                    label: '可用范围',
                    value: result.firstUsable == result.lastUsable
                        ? result.firstUsable
                        : '${result.firstUsable} ~ ${result.lastUsable}',
                    copyable: true,
                  ),
                  ToolResultRow(label: '可用主机', value: '${result.usableHosts}'),
                  ToolResultRow(
                    label: '地址总数',
                    value: '${result.totalAddresses}',
                  ),
                  if (result.isPointToPoint)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Text(
                        '/31 为点对点链路，无独立网络与广播地址',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  SelectableText(
                    result.mask
                        .split('.')
                        .map(
                          (part) =>
                              int.parse(part).toRadixString(2).padLeft(8, '0'),
                        )
                        .join('.'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
