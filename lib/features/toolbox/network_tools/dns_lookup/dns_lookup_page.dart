import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../domain/dns_resolver.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
