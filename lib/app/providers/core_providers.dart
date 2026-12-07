import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/biometric_service.dart';
import '../../core/security/encryption_service.dart';
import '../../core/security/secure_clipboard_service.dart';
import '../../core/services/app_settings_service.dart';
import '../../core/services/file_storage_service.dart';
import '../../core/services/image_preprocess_service.dart';
import '../../core/services/image_source_service.dart';
import '../../core/services/ocr_service.dart';
import '../../core/services/qr_scan_service.dart';
import '../../core/services/secure_storage_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/services/storage_usage_service.dart';
import '../../core/services/system_settings_service.dart';
import '../../core/services/temp_file_service.dart';
import '../../core/services/timezone_service.dart';
import 'database_providers.dart';

/// 基础设施装配：只放跨模块复用的能力，不放任何具体业务状态。
///
/// 生命周期约定（见 `docs/PROVIDER_CATALOG.md`）：
/// - 数据库、时区、本地配置、安全存储、通知服务由 `main` 注入；
/// - 其余服务跟随 `ProviderScope` 存活（应用级单例），需要释放的在这里注册
///   `ref.onDispose`，页面不得自己 new 出第二个实例。

final Provider<TimezoneService> timezoneServiceProvider =
    Provider<TimezoneService>(
      (ref) => throw StateError('timezoneServiceProvider 必须在 main 中注入'),
    );

final Provider<StorageService> storageServiceProvider =
    Provider<StorageService>(
      (ref) => throw StateError('storageServiceProvider 必须在 main 中注入'),
    );

final Provider<SecureStorageService> secureStorageServiceProvider =
    Provider<SecureStorageService>((ref) => SecureStorageService());

/// 系统设置跳转与电池优化/后台限制检测（原生 MethodChannel）。
final Provider<SystemSettingsService> systemSettingsServiceProvider =
    Provider<SystemSettingsService>((ref) => const SystemSettingsService());

/// 非敏感应用配置（工作台、知识库、MFA、网络与备份偏好）。
final Provider<AppSettingsService> appSettingsServiceProvider =
    Provider<AppSettingsService>(
      (ref) => AppSettingsService(ref.watch(storageServiceProvider)),
    );

/// 应用私有文件存储（知识附件、备份文件）。
final Provider<FileStorageService> fileStorageServiceProvider =
    Provider<FileStorageService>((ref) => FileStorageService());

/// 缓存目录临时图片管理（OCR 中间图、裁剪输出）。
///
/// 使用进程内单例：清理时需要知道哪些文件正被识别流程使用。
final Provider<TempFileService> tempFileServiceProvider =
    Provider<TempFileService>((ref) => TempFileService());

/// 存储占用统计与安全清理（设置页「存储空间」）。
final Provider<StorageUsageService> storageUsageServiceProvider =
    Provider<StorageUsageService>(
      (ref) => StorageUsageService(
        database: ref.watch(appDatabaseProvider),
        fileStorage: ref.watch(fileStorageServiceProvider),
        tempFiles: ref.watch(tempFileServiceProvider),
      ),
    );

/// 认证加密服务（AES-256-GCM + PBKDF2）。
final Provider<EncryptionService> encryptionServiceProvider =
    Provider<EncryptionService>((ref) => EncryptionService());

/// 本地身份验证（指纹 / Face ID / 设备凭证）。
final Provider<LocalAuthenticator> localAuthenticatorProvider =
    Provider<LocalAuthenticator>((ref) => BiometricService());

/// 敏感剪贴板：复制后自动清理，且不会覆盖用户后续复制的内容。
final Provider<SecureClipboardService> secureClipboardServiceProvider =
    Provider<SecureClipboardService>((ref) {
      final service = SecureClipboardService();
      ref.onDispose(service.dispose);
      return service;
    });

/// 本机二维码识别（ML Kit 条码识别）。
final Provider<QrScanService> qrScanServiceProvider = Provider<QrScanService>((
  ref,
) {
  final service = QrScanService();
  ref.onDispose(service.dispose);
  return service;
});

// ---------------------------------------------------------------- 图片与 OCR

final Provider<ImageSourceService> imageSourceServiceProvider =
    Provider<ImageSourceService>((ref) => ImageSourceService());

final Provider<ImagePreprocessService> imagePreprocessServiceProvider =
    Provider<ImagePreprocessService>((ref) => const ImagePreprocessService());

/// 本地 OCR 服务。识别引擎为 ML Kit 中文模型，全程离线。
final Provider<OcrService> ocrServiceProvider = Provider<OcrService>((ref) {
  final service = OcrService(
    preprocess: ref.watch(imagePreprocessServiceProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
