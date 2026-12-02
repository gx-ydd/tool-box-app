import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../data/models/asset.dart';
import 'asset_type_icon.dart';

/// 资产列表卡片。
class AssetCard extends StatelessWidget {
  const AssetCard({super.key, required this.asset, this.onTap});

  final Asset asset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = AssetTypeIcons.colorOf(asset.assetType, scheme);
    final expiry = _expiryLabel(scheme);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Icon(
                  AssetTypeIcons.iconOf(asset.assetType),
                  size: 20,
                  color: color,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      asset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: <Widget>[
                        _Tag(label: asset.assetType.label, color: color),
                        if (expiry != null)
                          _Tag(
                            label: expiry.$1,
                            color: expiry.$2,
                            icon: Icons.event_outlined,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      if (asset.provider != null && asset.provider!.isNotEmpty) asset.provider!,
      if (asset.region != null && asset.region!.isNotEmpty) asset.region!,
      if (asset.externalId != null && asset.externalId!.isNotEmpty)
        asset.externalId!,
      if (asset.publicIp != null && asset.publicIp!.isNotEmpty) asset.publicIp!,
    ];
    return parts.isEmpty ? '未填写厂商与实例信息' : parts.join(' · ');
  }

  /// 返回（文案，颜色）。
  (String, Color)? _expiryLabel(ColorScheme scheme) {
    final expiresAt = asset.expiresAt;
    if (expiresAt == null) return null;
    final days = asset.daysUntilExpiry()!;
    final date = DateTimeUtils.formatDate(expiresAt.toLocal());
    if (days < 0) {
      return ('$date · 已过期 ${-days} 天', scheme.error);
    }
    if (days == 0) return ('$date · 今天到期', scheme.error);
    if (days <= 30) {
      return ('$date · 剩 $days 天', const Color(0xFFB45309));
    }
    return ('$date · 剩 $days 天', scheme.onSurfaceVariant);
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
