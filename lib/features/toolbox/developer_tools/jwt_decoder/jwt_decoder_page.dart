import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../domain/jwt_decoder.dart';
import '../../presentation/widgets/tool_widgets.dart';

/// JWT 解析（只解码，不验证签名）。
class JwtToolPage extends StatefulWidget {
  const JwtToolPage({super.key});

  @override
  State<JwtToolPage> createState() => _JwtToolPageState();
}

class _JwtToolPageState extends State<JwtToolPage> {
  final TextEditingController _input = TextEditingController();
  JwtDecoded? _decoded;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _decode() {
    try {
      final decoded = JwtDecoder.decode(_input.text);
      setState(() {
        _decoded = decoded;
        _error = null;
      });
    } on AppException catch (error) {
      setState(() {
        _error = error.message;
        _decoded = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decoded = _decoded;
    return ToolPageScaffold(
      title: 'JWT 解析',
      subtitle: '仅解码内容，不校验签名；请勿在共享设备上留下 Token',
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: theme.colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '解码成功不代表签名验证通过。本工具不联网、不保存内容，也不会发送给 AI。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ToolErrorBanner(message: _error!),
        ToolInputCard(
          controller: _input,
          label: 'JWT',
          hint: 'eyJhbGciOi...',
          maxLines: 6,
          onClear: () => setState(() {
            _input.clear();
            _decoded = null;
            _error = null;
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: _decode, child: const Text('解析')),
        const SizedBox(height: AppSpacing.md),
        if (decoded != null) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  ToolResultRow(label: '算法', value: decoded.algorithm ?? '未声明'),
                  ToolResultRow(label: '签发方', value: decoded.issuer ?? '—'),
                  ToolResultRow(label: '主体', value: decoded.subject ?? '—'),
                  if (decoded.audience.isNotEmpty)
                    ToolResultRow(
                      label: '受众',
                      value: decoded.audience.join('、'),
                    ),
                  ToolResultRow(
                    label: '签发时间',
                    value: decoded.issuedAt == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.issuedAt!),
                  ),
                  ToolResultRow(
                    label: '生效时间',
                    value: decoded.notBefore == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.notBefore!),
                  ),
                  ToolResultRow(
                    label: '过期时间',
                    value: decoded.expiresAt == null
                        ? '—'
                        : DateTimeUtils.formatDateTime(decoded.expiresAt!),
                    valueColor: decoded.isExpired
                        ? theme.colorScheme.error
                        : null,
                  ),
                  ToolResultRow(
                    label: '状态',
                    value: decoded.isExpired
                        ? '已过期'
                        : decoded.isNotYetValid
                        ? '尚未生效'
                        : '时间字段正常',
                    valueColor: decoded.isExpired || decoded.isNotYetValid
                        ? theme.colorScheme.error
                        : null,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ToolOutputCard(title: 'Header', content: decoded.headerJson),
          const SizedBox(height: AppSpacing.md),
          ToolOutputCard(title: 'Payload', content: decoded.payloadJson),
        ],
      ],
    );
  }
}
