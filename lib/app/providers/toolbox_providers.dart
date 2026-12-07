import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/toolbox/domain/dns_resolver.dart';
import '../../features/toolbox/domain/network_probe_service.dart';
import '../../features/toolbox/domain/password_generator.dart';
import '../../features/ssl_checker/domain/services/ssl_asset_service.dart';
import '../../features/ssl_checker/domain/services/ssl_checker_service.dart';
import 'asset_providers.dart';
import 'database_providers.dart';

/// 工具箱（工作台工具）装配。
///
/// 工具本身是纯逻辑服务，不持有 UI 状态；工具页面各自在
/// `features/toolbox/.../presentation` 内定义局部状态。
final Provider<PasswordGenerator> passwordGeneratorProvider =
    Provider<PasswordGenerator>((ref) => PasswordGenerator());

final Provider<DnsResolver> dnsResolverProvider = Provider<DnsResolver>(
  (ref) => DnsResolver(),
);

final Provider<NetworkProbeService> networkProbeServiceProvider =
    Provider<NetworkProbeService>((ref) => NetworkProbeService());

final Provider<SslCheckerService> sslCheckerServiceProvider =
    Provider<SslCheckerService>((ref) => SslCheckerService());

final Provider<SslAssetService> sslAssetServiceProvider =
    Provider<SslAssetService>(
      (ref) => SslAssetService(
        assetRepository: ref.watch(assetRepositoryProvider),
        recordDao: ref.watch(sslRecordDaoProvider),
        taskLinkService: ref.watch(assetTaskLinkServiceProvider),
      ),
    );
