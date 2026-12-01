import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';

/// 敏感信息存储（flutter_secure_storage 封装）。
///
/// 用于保存 AI 服务的 API Key。禁止将密钥写入 SQLite、普通配置或日志。
class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Keychain / Keystore 不可用时返回 `null`，由调用方提示用户重新配置。
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (error, stackTrace) {
      LoggerUtils.e('读取安全存储失败', error: error, stackTrace: stackTrace);
      throw const AppException(AppErrorType.unknown, '无法读取本地安全存储，请检查系统权限后重试');
    }
  }

  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (error, stackTrace) {
      LoggerUtils.e('写入安全存储失败', error: error, stackTrace: stackTrace);
      throw const AppException(AppErrorType.unknown, '无法保存敏感配置，请检查系统权限后重试');
    }
  }

  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (error, stackTrace) {
      LoggerUtils.e('删除安全存储失败', error: error, stackTrace: stackTrace);
    }
  }

  Future<bool> containsKey(String key) async {
    try {
      return (await _storage.read(key: key))?.isNotEmpty ?? false;
    } catch (_) {
      return false;
    }
  }
}
