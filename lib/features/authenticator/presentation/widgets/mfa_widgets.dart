import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/security/sensitive_data_guard.dart';
import '../../domain/services/totp_service.dart';

/// 验证码倒计时圆环。
class MfaCountdownRing extends StatelessWidget {
  const MfaCountdownRing({super.key, required this.window, this.size = 36});

  final TotpWindow window;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = window.remainingSeconds;
    final isUrgent = remaining <= 5;
    final color = isUrgent
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CircularProgressIndicator(
            value: remaining / window.periodSeconds,
            strokeWidth: 3,
            backgroundColor: theme.colorScheme.outlineVariant.withValues(
              alpha: 0.4,
            ),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
          Text(
            '$remaining',
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// 验证码展示文本（支持遮蔽）。
class MfaCodeText extends StatelessWidget {
  const MfaCodeText({
    super.key,
    required this.code,
    this.masked = false,
    this.digits = 6,
  });

  final String code;
  final bool masked;
  final int digits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = masked ? SensitiveDataGuard.maskCode(code) : code;
    final formatted = text.length == digits
        ? '${text.substring(0, digits ~/ 2)} ${text.substring(digits ~/ 2)}'
        : text;
    return Text(
      formatted,
      style: theme.textTheme.headlineSmall?.copyWith(
        fontFamily: 'monospace',
        fontWeight: FontWeight.w700,
        letterSpacing: 2,
      ),
    );
  }
}

/// 锁定状态下的验证入口。
class MfaLockGate extends ConsumerWidget {
  const MfaLockGate({super.key, required this.onUnlocked});

  final Future<void> Function() onUnlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockService = ref.watch(mfaLockServiceProvider);
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: lockService.state,
      builder: (context, state, _) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 34,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('验证器已锁定', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '为了保护验证码安全，进入前需要进行本机身份验证。'
                  '验证码仅在解锁会话期间显示，不会写入数据库。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (state.message != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    state.message!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: state.authenticating
                      ? null
                      : () async {
                          final result = await lockService.unlock();
                          if (result.isSuccess) await onUnlocked();
                        },
                  icon: state.authenticating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.fingerprint_rounded),
                  label: Text(state.authenticating ? '验证中…' : '验证身份'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
