/// 统一的应用错误模型。
///
/// 所有对外抛出的异常都应转换为 [AppException]，由 UI 层展示 [message]，
/// [detail] 仅用于日志排查且必须已完成脱敏。
enum AppErrorType {
  /// 用户输入校验失败。
  validation,

  /// 本地数据库操作失败。
  database,

  /// 网络不可用或请求失败。
  network,

  /// 请求超时。
  timeout,

  /// 鉴权失败（如 API Key 无效）。
  unauthorized,

  /// 触发限流。
  rateLimited,

  /// 余额不足或额度耗尽。
  insufficientQuota,

  /// 服务端异常。
  server,

  /// 用户主动取消。
  cancelled,

  /// 未归类的异常。
  unknown,
}

class AppException implements Exception {
  const AppException(this.type, this.message, {this.detail, this.statusCode});

  final AppErrorType type;

  /// HTTP 状态码（仅网络类异常携带），用于区分「参数不被支持」与真实故障。
  final int? statusCode;

  /// 面向用户的可读提示，禁止包含堆栈或敏感信息。
  final String message;

  /// 内部排查信息，写日志前需脱敏。
  final String? detail;

  bool get isRetryable =>
      type == AppErrorType.network ||
      type == AppErrorType.timeout ||
      type == AppErrorType.server ||
      type == AppErrorType.rateLimited;

  @override
  String toString() =>
      'AppException(${type.name}): $message${detail == null ? '' : ' | $detail'}';
}

/// 数据库版本不兼容的原因。
enum DatabaseVersionReason {
  /// 数据库文件版本高于当前应用代码（用户降级安装了旧版本）。
  downgrade,

  /// 缺少从某一版本升级所需的迁移脚本。
  missingMigration,
}

/// 数据库文件版本与应用代码不兼容。
///
/// 这是**明确拒绝**而不是自动修复：不删除数据库、不重建表、不覆盖版本号，
/// 原始数据保持原样，用户升级回新版本后可继续使用。
///
/// [detail] 保留原始错误信息，仅用于 Debug 诊断与日志，禁止直接展示给用户。
class DatabaseVersionException extends AppException {
  DatabaseVersionException({
    required this.reason,
    required this.fileVersion,
    required this.codeVersion,
    required String message,
    String? detail,
  }) : super(AppErrorType.database, message, detail: detail);

  final DatabaseVersionReason reason;

  /// 数据库文件中记录的版本（`PRAGMA user_version`）。
  final int fileVersion;

  /// 当前应用代码期望的版本。
  final int codeVersion;

  @override
  String toString() =>
      'DatabaseVersionException(${reason.name}): file=v$fileVersion, '
      'code=v$codeVersion | $message';
}

/// 把任意异常转换为面向用户的提示。
///
/// 只有 [AppException] 的 `message` 允许展示给用户；其余异常一律使用兜底文案，
/// 原始异常与堆栈只写日志，禁止出现在界面上。
String userMessageOf(Object error, {String fallback = '操作失败，请稍后重试'}) {
  if (error is AppException) return error.message;
  return fallback;
}
