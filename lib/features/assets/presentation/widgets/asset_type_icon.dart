import 'package:flutter/material.dart';

import '../../data/models/asset_type.dart';

/// 资产类型的图标与配色。
///
/// 与任务分类的 `CategoryIcons` 分离：资产类型是固定枚举，
/// 颜色只用于辅助识别，不承载业务状态语义。
class AssetTypeIcons {
  AssetTypeIcons._();

  static IconData iconOf(AssetType type) {
    return switch (type) {
      AssetType.cloudServer => Icons.dns_rounded,
      AssetType.physicalServer => Icons.storage_rounded,
      AssetType.virtualMachine => Icons.memory_rounded,
      AssetType.sslCertificate => Icons.verified_user_outlined,
      AssetType.domain => Icons.language_rounded,
      AssetType.database => Icons.dataset_rounded,
      AssetType.objectStorage => Icons.cloud_queue_rounded,
      AssetType.loadBalancer => Icons.alt_route_rounded,
      AssetType.cdn => Icons.public_rounded,
      AssetType.softwareLicense => Icons.key_rounded,
      AssetType.networkDevice => Icons.router_outlined,
      AssetType.other => Icons.inventory_2_outlined,
    };
  }

  static Color colorOf(AssetType type, ColorScheme scheme) {
    return switch (type) {
      AssetType.cloudServer => scheme.primary,
      AssetType.physicalServer => scheme.tertiary,
      AssetType.virtualMachine => scheme.secondary,
      AssetType.sslCertificate => const Color(0xFFC5221F),
      AssetType.domain => const Color(0xFF7C3AED),
      AssetType.database => const Color(0xFF0F766E),
      AssetType.objectStorage => const Color(0xFF0369A1),
      AssetType.loadBalancer => const Color(0xFFB45309),
      AssetType.cdn => const Color(0xFF1D4ED8),
      AssetType.softwareLicense => const Color(0xFF9333EA),
      AssetType.networkDevice => const Color(0xFF475569),
      AssetType.other => scheme.onSurfaceVariant,
    };
  }
}
