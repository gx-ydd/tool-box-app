import 'dart:convert';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../assets/data/models/asset.dart';
import '../../../assets/data/models/asset_type.dart';
import '../../../assets/data/repositories/asset_repository.dart';
import '../../../assets/domain/services/asset_task_link_service.dart';
import '../../../tasks/data/models/task_definition.dart';
import '../../data/dao/ssl_record_dao.dart';
import '../../data/models/ssl_check_record.dart';
import 'ssl_checker_service.dart';

/// 证书资产同步结果。
class SslAssetSyncResult {
  const SslAssetSyncResult({
    required this.asset,
    required this.created,
    required this.expiryUpdated,
  });

  final Asset asset;
  final bool created;
  final bool expiryUpdated;
}

/// 续费提醒结果。
class SslRenewalResult {
  const SslRenewalResult({this.task, this.message});

  final TaskDefinition? task;
  final String? message;

  bool get hasTask => task != null;
}

/// SSL 检测与 IT 资产的联动服务。
///
/// 约定：
/// - 证书续期任务统一通过 `AssetTaskLinkService.createRenewalTask` 创建（幂等）；
/// - 无真实到期时间时不生成提醒任务；
/// - 重复检测不会重复创建相同资产与相同续费任务；
/// - 证书更新后保留全部历史检测记录。
class SslAssetService {
  SslAssetService({
    required AssetRepository assetRepository,
    required SslRecordDao recordDao,
    required AssetTaskLinkService taskLinkService,
  }) : _assetRepository = assetRepository,
       _recordDao = recordDao,
       _taskLinkService = taskLinkService;

  final AssetRepository _assetRepository;
  final SslRecordDao _recordDao;
  final AssetTaskLinkService _taskLinkService;

  static const String _provider = 'ssl';

  /// 证书资产去重键：只依据「主机 + 端口」，不依据名称。
  static String? identityKeyOf(String hostname, int port) =>
      Asset.buildIdentityKey(
        provider: _provider,
        externalId: '${hostname.toLowerCase()}:$port',
      );

  /// 查找已关联的证书资产。
  Future<Asset?> findLinkedAsset(SslCheckResult result) async {
    final key = identityKeyOf(result.hostname, result.port);
    if (key == null) return null;
    return _assetRepository.findByIdentityKey(key);
  }

  /// 保存检测记录；[assetId] 存在时一并关联。
  Future<SslCheckRecord> saveRecord(
    SslCheckResult result, {
    String? assetId,
  }) async {
    final record = SslCheckRecord.fromResult(
      result,
      id: IdUtils.next(),
      assetId: assetId,
    );
    await _recordDao.insert(record);
    return record;
  }

  /// 创建或更新证书资产。
  ///
  /// [existingAssetId] 由用户选择「关联已有资产」时传入。
  Future<SslAssetSyncResult> syncAsset({
    required SslCheckResult result,
    String? existingAssetId,
    int? advanceDays,
  }) async {
    if (!result.isSuccess) {
      throw const AppException(AppErrorType.validation, '检测未成功，无法创建证书资产');
    }
    final expiresAt = result.validUntil;
    if (expiresAt == null) {
      throw const AppException(AppErrorType.validation, '未能获取证书到期时间，无法创建证书资产');
    }

    final now = DateTime.now();
    final attributes = _buildAttributes(result);
    final days = (advanceDays ?? AppConstants.sslDefaultReminderDays).clamp(
      0,
      365,
    );

    Asset? existing;
    if (existingAssetId != null && existingAssetId.isNotEmpty) {
      existing = await _assetRepository.findById(existingAssetId);
      if (existing == null) {
        throw const AppException(AppErrorType.validation, '所选资产不存在或已归档');
      }
    } else {
      existing = await findLinkedAsset(result);
    }

    if (existing != null) {
      final previousExpiry = existing.expiresAt;
      final expiryChanged =
          previousExpiry == null || previousExpiry.toUtc() != expiresAt.toUtc();
      final updated = existing.copyWith(
        name: existing.name.trim().isEmpty
            ? _displayName(result)
            : existing.name,
        expiresAt: () => expiresAt,
        advanceReminderDays: days,
        attributes: <String, dynamic>{...existing.attributes, ...attributes},
        updatedAt: now,
      );
      await _assetRepository.update(updated);
      return SslAssetSyncResult(
        asset: updated,
        created: false,
        expiryUpdated: expiryChanged,
      );
    }

    final identityKey = identityKeyOf(result.hostname, result.port);
    final asset = Asset(
      id: IdUtils.next(),
      name: _displayName(result),
      assetType: AssetType.sslCertificate,
      provider: _provider,
      accountKey: '',
      externalId: '${result.hostname.toLowerCase()}:${result.port}',
      billingType: null,
      expiresAt: expiresAt,
      advanceReminderDays: days,
      attributes: attributes,
      identityKey: identityKey,
      source: 'ssl_check',
      createdAt: now,
      updatedAt: now,
    );
    await _assetRepository.save(asset);
    return SslAssetSyncResult(asset: asset, created: true, expiryUpdated: true);
  }

  /// 创建或复用证书更换提醒（幂等）。
  Future<SslRenewalResult> ensureRenewalTask(
    Asset asset, {
    int? advanceDays,
    DateTime? reminderAt,
  }) async {
    if (asset.expiresAt == null) {
      return const SslRenewalResult(message: '证书没有真实到期时间，未生成提醒任务');
    }
    try {
      final task = await _taskLinkService.createRenewalTask(
        asset,
        reminderAt: reminderAt,
        advanceDays: advanceDays,
      );
      return SslRenewalResult(task: task);
    } on AppException catch (error) {
      return SslRenewalResult(message: error.message);
    }
  }

  /// 历史检测记录。
  Future<List<SslCheckRecord>> history(String hostname, int port) =>
      _recordDao.listByHost(hostname, port);

  Future<List<SslCheckRecord>> historyOfAsset(String assetId) =>
      _recordDao.listByAsset(assetId);

  /// 与上一次成功检测相比，证书指纹是否变化（用于提示证书已更换）。
  Future<bool> fingerprintChanged(SslCheckResult result) async {
    final latest = await _recordDao.latestForHost(result.hostname, result.port);
    final previous = latest?.fingerprintSha256;
    final current = result.fingerprintSha256;
    if (previous == null || current == null) return false;
    return previous.toUpperCase() != current.toUpperCase();
  }

  /// 把历史检测记录补挂到指定资产（关联已有资产时使用）。
  Future<void> linkRecordsToAsset({
    required String hostname,
    required int port,
    required String assetId,
  }) async {
    final records = await _recordDao.listByHost(hostname, port, limit: 100);
    for (final record in records) {
      if (record.assetId == assetId) continue;
      await _recordDao.linkAsset(recordId: record.id, assetId: assetId);
    }
  }

  String _displayName(SslCheckResult result) {
    final cn = result.commonName?.trim() ?? '';
    if (cn.isNotEmpty) return cn;
    return result.hostname;
  }

  Map<String, dynamic> _buildAttributes(SslCheckResult result) {
    return <String, dynamic>{
      'ssl_hostname': result.hostname,
      'ssl_port': result.port,
      'ssl_common_name': result.commonName,
      'ssl_issuer': result.issuer,
      'ssl_serial_number': result.serialNumber,
      'ssl_fingerprint_sha256': result.fingerprintSha256,
      'ssl_san': result.sanList,
      'ssl_hostname_match': result.hostnameMatch,
      'ssl_chain_trusted': result.chainTrusted,
      'ssl_valid_from': result.validFrom == null
          ? null
          : DateTimeUtils.toUtcMs(result.validFrom!),
      'ssl_checked_at': DateTimeUtils.toUtcMs(result.checkedAt),
      'expiry_source': 'ssl_check',
      'ssl_chain': _decodeChain(result.certificateChainJson),
    };
  }

  Object? _decodeChain(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } on Object {
      return null;
    }
  }
}
