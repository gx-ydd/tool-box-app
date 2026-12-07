import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../domain/subnet_calculator.dart';
import '../../presentation/widgets/tool_widgets.dart';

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
