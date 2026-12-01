import '../../../../core/services/secure_storage_service.dart';
import '../../../../core/services/storage_service.dart';
import '../models/ai_config.dart';

/// AI 配置仓储。
///
/// - 普通参数保存在 shared_preferences；
/// - API Key 仅保存在系统安全存储中，绝不写入数据库或日志。
class AiConfigRepository {
  AiConfigRepository({
    required StorageService storage,
    required SecureStorageService secureStorage,
  }) : _storage = storage,
       _secureStorage = secureStorage;

  static const String configKey = 'ai_config';
  static const String apiKeyKey = 'ai_api_key';

  final StorageService _storage;
  final SecureStorageService _secureStorage;

  AiConfig load() {
    final raw = _storage.getString(configKey);
    if (raw == null || raw.isEmpty) return const AiConfig();
    return AiConfig.decode(raw);
  }

  Future<void> save(AiConfig config) async {
    await _storage.setString(configKey, config.encode());
  }

  Future<String?> readApiKey() => _secureStorage.read(apiKeyKey);

  Future<void> saveApiKey(String apiKey) =>
      _secureStorage.write(apiKeyKey, apiKey.trim());

  Future<bool> hasApiKey() async {
    final key = await readApiKey();
    return key != null && key.trim().isNotEmpty;
  }

  Future<void> clearApiKey() => _secureStorage.delete(apiKeyKey);

  /// 是否已完成基础配置（服务地址、模型、API Key 均存在）。
  Future<bool> isReady() async {
    final config = load();
    if (!config.isConfigured) return false;
    return hasApiKey();
  }
}
