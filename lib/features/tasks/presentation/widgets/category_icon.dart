import 'package:flutter/material.dart';

import '../../data/models/task_category.dart';

/// 分类图标目录：把数据库中的图标标识映射为 Material 图标。
class CategoryIcons {
  CategoryIcons._();

  static const Map<String, IconData> _icons = <String, IconData>{
    'certificate': Icons.verified_user_outlined,
    'server': Icons.dns_outlined,
    'domain': Icons.language_rounded,
    'cloud': Icons.cloud_outlined,
    'license': Icons.receipt_long_outlined,
    'database': Icons.storage_rounded,
    'backup': Icons.backup_outlined,
    'restore': Icons.settings_backup_restore_rounded,
    'patch': Icons.system_update_alt_rounded,
    'security': Icons.security_rounded,
    'audit': Icons.manage_accounts_outlined,
    'key': Icons.key_outlined,
    'cleanup': Icons.cleaning_services_outlined,
    'network': Icons.router_outlined,
    'health': Icons.monitor_heart_outlined,
    'capacity': Icons.speed_rounded,
    'disaster': Icons.warning_amber_rounded,
    'other': Icons.label_outline_rounded,
  };

  static const Map<String, String> _labels = <String, String>{
    'certificate': '证书',
    'server': '服务器',
    'domain': '域名',
    'cloud': '云服务',
    'license': '授权',
    'database': '数据库',
    'backup': '备份',
    'restore': '恢复',
    'patch': '补丁',
    'security': '安全',
    'audit': '审计',
    'key': '密钥',
    'cleanup': '清理',
    'network': '网络',
    'health': '健康检查',
    'capacity': '容量',
    'disaster': '灾备',
    'other': '其他',
  };

  /// 可供选择器展示的图标标识。
  static List<String> get keys => _icons.keys.toList(growable: false);

  static IconData of(String? key) => _icons[key] ?? Icons.label_outline_rounded;

  static String label(String key) => _labels[key] ?? '其他';
}

/// 分类色板的预设颜色，保证浅色/深色模式下都有足够对比度。
class CategoryPalette {
  CategoryPalette._();

  static const List<int> colors = <int>[
    0xFF2F5FE0,
    0xFFC5221F,
    0xFFB45309,
    0xFF1E7B4D,
    0xFF0F766E,
    0xFF7C3AED,
    0xFF0E7490,
    0xFF5F6368,
  ];
}

/// 任务分类标签：图标 + 名称，颜色取自分类配置。
class CategoryChip extends StatelessWidget {
  const CategoryChip({
    super.key,
    required this.name,
    this.iconKey = 'other',
    this.colorValue,
    this.dense = false,
  });

  /// 由分类模型构造；分类缺失时使用快照名称与默认样式。
  factory CategoryChip.of(
    TaskCategory? category, {
    Key? key,
    bool dense = false,
    String fallbackName = '其他',
  }) {
    return CategoryChip(
      key: key,
      name: category?.name ?? fallbackName,
      iconKey: category?.icon ?? 'other',
      colorValue: category?.color,
      dense: dense,
    );
  }

  final String name;
  final String iconKey;

  /// ARGB 颜色；为空时使用主题的次要文字色。
  final int? colorValue;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorValue == null
        ? theme.colorScheme.onSurfaceVariant
        : Color(colorValue!);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(CategoryIcons.of(iconKey), size: dense ? 11 : 13, color: color),
          const SizedBox(width: 3),
          Text(
            name,
            style:
                (dense
                        ? theme.textTheme.labelSmall
                        : theme.textTheme.labelMedium)
                    ?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
