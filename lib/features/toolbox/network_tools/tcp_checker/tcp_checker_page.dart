import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/network_probe_service.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
