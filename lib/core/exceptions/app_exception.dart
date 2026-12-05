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

/// 把任意异常转换为面向用户的提示。
///
/// 只有 [AppException] 的 `message` 允许展示给用户；其余异常一律使用兜底文案，
/// 原始异常与堆栈只写日志，禁止出现在界面上。
String userMessageOf(Object error, {String fallback = '操作失败，请稍后重试'}) {
  if (error is AppException) return error.message;
  return fallback;
}
