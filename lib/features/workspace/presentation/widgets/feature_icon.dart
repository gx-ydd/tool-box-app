import 'package:flutter/material.dart';

import '../../../../core/registry/feature_descriptor.dart';

/// 功能图标映射：注册表只存 `iconKey`，具体图标由展示层决定。
IconData featureIconOf(String key) {
  switch (key) {
    case 'checklist':
      return Icons.checklist_rounded;
    case 'list':
      return Icons.list_alt_rounded;
    case 'add_task':
      return Icons.add_task_rounded;
    case 'calendar':
      return Icons.calendar_month_outlined;
    case 'assets':
      return Icons.inventory_2_outlined;
    case 'ocr':
      return Icons.document_scanner_outlined;
    case 'camera':
      return Icons.photo_camera_outlined;
    case 'category':
      return Icons.category_outlined;
    case 'health':
      return Icons.health_and_safety_outlined;
    case 'backup':
      return Icons.backup_outlined;
    case 'mfa':
      return Icons.shield_outlined;
    case 'password':
      return Icons.password_rounded;
    case 'hash':
      return Icons.tag_rounded;
    case 'qr':
      return Icons.qr_code_2_rounded;
    case 'certificate':
      return Icons.verified_user_outlined;
    case 'dns':
      return Icons.dns_outlined;
    case 'port':
      return Icons.settings_ethernet_rounded;
    case 'http':
      return Icons.http_rounded;
    case 'subnet':
      return Icons.lan_outlined;
    case 'json':
      return Icons.data_object_rounded;
    case 'base64':
      return Icons.swap_horiz_rounded;
    case 'url':
      return Icons.link_rounded;
    case 'uuid':
      return Icons.fingerprint_rounded;
    case 'timestamp':
      return Icons.schedule_rounded;
    case 'cron':
      return Icons.alarm_rounded;
    case 'jwt':
      return Icons.key_outlined;
    case 'regex':
      return Icons.find_replace_rounded;
    default:
      return Icons.widgets_outlined;
  }
}

/// 工作台功能磁贴。
class FeatureTile extends StatelessWidget {
  const FeatureTile({
    super.key,
    required this.entry,
    required this.onTap,
    this.onLongPress,
    this.compact = false,
  });

  final FeatureEntry entry;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final descriptor = entry.descriptor;
    return InkWell(
      borderRadius: BorderRadius.circular(compact ? 12 : 16),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: EdgeInsets.all(compact ? 6 : 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.35,
          ),
          borderRadius: BorderRadius.circular(compact ? 12 : 16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Icon(
                  featureIconOf(descriptor.iconKey),
                  size: compact ? 20 : 26,
                  color: descriptor.isSensitive
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
                if (descriptor.requiresNetwork)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Icon(
                      Icons.wifi_rounded,
                      size: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            SizedBox(height: compact ? 2 : 6),
            Text(
              descriptor.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  (compact
                          ? theme.textTheme.labelSmall
                          : theme.textTheme.labelMedium)
                      ?.copyWith(fontWeight: FontWeight.w500),
            ),
            if (!compact)
              Text(
                descriptor.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
