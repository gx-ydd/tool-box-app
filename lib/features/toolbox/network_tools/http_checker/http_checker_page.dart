import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../domain/network_probe_service.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
