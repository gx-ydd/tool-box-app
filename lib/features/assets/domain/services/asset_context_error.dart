import '../../../../core/exceptions/app_exception.dart';

/// 资产 AI 分析过程中的错误分类。
///
/// 把不同失败原因显式区分，避免「所有网络错误都被当成上下文超限」：
/// - [contextLengthExceeded] 触发自动拆分重试；
/// - [payloadTooLarge]（HTTP 413）触发缩小批次；
/// - [rateLimited] 按 Retry-After 退避；
/// - 其余错误直接抛给用户。
enum AssetAiErrorKind {
  /// 输入超过模型上下文窗口（context_length_exceeded / context window exceeded）。
  contextLengthExceeded,

  /// 请求体超过服务端限制（HTTP 413）。
  payloadTooLarge,

  /// 输出被 max_tokens 截断（finish_reason=length）。
  outputTruncated,

  /// 触发限流（HTTP 429）。
  rateLimited,

  /// 鉴权失败（HTTP 401/403）。
  unauthorized,

  /// 余额不足（HTTP 402）。
  insufficientQuota,

  /// 接口或模型不存在（HTTP 404）。
  notFound,

  /// 参数不被服务接受（HTTP 400/422），例如 response_format 不支持。
  badRequest,

  /// 网络或连接超时。
  timeout,

  /// 网络不可用。
  network,

  /// 服务端异常（5xx）。
  server,

  /// 用户主动取消。
  cancelled,

  /// 未归类的异常。
  unknown,
}

/// 资产 AI 错误，携带分类与可重试信息。
class AssetAiError {
  const AssetAiError({
    required this.kind,
    required this.message,
    this.detail,
    this.statusCode,
    this.retryAfterSeconds,
    this.rawResponse,
  });

  final AssetAiErrorKind kind;
  final String message;

  /// 已脱敏的内部排查信息。
  final String? detail;
  final int? statusCode;

  /// 限流时服务端建议的等待秒数（来自 Retry-After 头）。
  final int? retryAfterSeconds;

  /// 模型原始返回内容（仅输出解析失败时携带）。
  final String? rawResponse;

  /// 是否值得「缩小批次重试」：仅上下文超限、请求体超限、输出截断三类。
  bool get shouldShrinkBatch =>
      kind == AssetAiErrorKind.contextLengthExceeded ||
      kind == AssetAiErrorKind.payloadTooLarge ||
      kind == AssetAiErrorKind.outputTruncated;

  /// 是否值得「按退避重试」：限流、超时、网络、5xx。
  bool get shouldBackoffRetry =>
      kind == AssetAiErrorKind.rateLimited ||
      kind == AssetAiErrorKind.timeout ||
      kind == AssetAiErrorKind.network ||
      kind == AssetAiErrorKind.server;

  /// 转换为面向用户的 [AppException]。
  AppException toAppException() {
    final type = switch (kind) {
      AssetAiErrorKind.contextLengthExceeded ||
      AssetAiErrorKind.payloadTooLarge ||
      AssetAiErrorKind.outputTruncated => AppErrorType.server,
      AssetAiErrorKind.rateLimited => AppErrorType.rateLimited,
      AssetAiErrorKind.unauthorized => AppErrorType.unauthorized,
      AssetAiErrorKind.insufficientQuota => AppErrorType.insufficientQuota,
      AssetAiErrorKind.timeout => AppErrorType.timeout,
      AssetAiErrorKind.network => AppErrorType.network,
      AssetAiErrorKind.cancelled => AppErrorType.cancelled,
      _ => AppErrorType.server,
    };
    return AppException(type, message, detail: detail, statusCode: statusCode);
  }
}

/// 错误分类器：把 [AppException] / Dio 状态码 / 模型返回内容映射为 [AssetAiError]。
///
/// 刻意保留对「上下文超限」的精确识别——这是后续自动拆分重试的触发条件，
/// 不能与普通 5xx 或网络错误混为一谈。
class AssetAiErrorClassifier {
  const AssetAiErrorClassifier();

  /// 上下文超限关键词（覆盖 OpenAI、DeepSeek、Moonshot、通义等常见兼容服务的报错文案）。
  static const List<String> _contextLengthKeywords = <String>[
    'context_length_exceeded',
    'context window',
    'maximum context',
    'context length',
    'too many tokens',
    'tokens exceeded',
    'input too long',
    'prompt too long',
    'exceeds the model',
    '上下文长度',
    '超出上下文',
    'token 数量超',
  ];

  /// 从已抛出的 [AppException] 还原错误分类。
  AssetAiError fromAppException(AppException error) {
    final status = error.statusCode;
    final text = '${error.message} ${error.detail ?? ''}'.toLowerCase();
    if (_isContextLength(text)) {
      return AssetAiError(
        kind: AssetAiErrorKind.contextLengthExceeded,
        message: error.message,
        detail: error.detail,
        statusCode: status,
      );
    }
    switch (error.type) {
      case AppErrorType.rateLimited:
        return AssetAiError(
          kind: AssetAiErrorKind.rateLimited,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      case AppErrorType.unauthorized:
        return AssetAiError(
          kind: status == 403
              ? AssetAiErrorKind.unauthorized
              : AssetAiErrorKind.unauthorized,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      case AppErrorType.insufficientQuota:
        return AssetAiError(
          kind: AssetAiErrorKind.insufficientQuota,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      case AppErrorType.timeout:
        return AssetAiError(
          kind: AssetAiErrorKind.timeout,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      case AppErrorType.network:
        return AssetAiError(
          kind: AssetAiErrorKind.network,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      case AppErrorType.cancelled:
        return AssetAiError(
          kind: AssetAiErrorKind.cancelled,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
      default:
        if (status == 413) {
          return AssetAiError(
            kind: AssetAiErrorKind.payloadTooLarge,
            message: '请求体超过服务端限制，已缩小批次重试',
            detail: error.detail,
            statusCode: status,
          );
        }
        if (status == 404) {
          return AssetAiError(
            kind: AssetAiErrorKind.notFound,
            message: error.message,
            detail: error.detail,
            statusCode: status,
          );
        }
        if (status == 400 || status == 422) {
          return AssetAiError(
            kind: AssetAiErrorKind.badRequest,
            message: error.message,
            detail: error.detail,
            statusCode: status,
          );
        }
        if (status != null && status >= 500) {
          return AssetAiError(
            kind: AssetAiErrorKind.server,
            message: error.message,
            detail: error.detail,
            statusCode: status,
          );
        }
        return AssetAiError(
          kind: AssetAiErrorKind.unknown,
          message: error.message,
          detail: error.detail,
          statusCode: status,
        );
    }
  }

  /// 从 HTTP 响应体文本中识别是否为上下文超限。
  ///
  /// 部分兼容服务用 400/413/500 包裹上下文超限错误，
  /// 必须看响应体关键词才能确定真实原因。
  AssetAiError? maybeContextLengthFromBody({
    required int statusCode,
    required String body,
    String? defaultMessage,
  }) {
    if (!_isContextLength(body.toLowerCase())) return null;
    return AssetAiError(
      kind: AssetAiErrorKind.contextLengthExceeded,
      message: defaultMessage ?? '当前批次数据超过模型上下文容量，已自动拆分重试',
      statusCode: statusCode,
    );
  }

  /// 输出被 finish_reason=length 截断。
  AssetAiError outputTruncated({String? message}) {
    return AssetAiError(
      kind: AssetAiErrorKind.outputTruncated,
      message: message ?? 'AI 输出达到长度上限被截断，已缩小批次重试',
    );
  }

  bool _isContextLength(String text) {
    for (final keyword in _contextLengthKeywords) {
      if (text.contains(keyword)) return true;
    }
    return false;
  }
}
