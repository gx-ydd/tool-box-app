import '../localization/app_error_messages.dart';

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
  const AppException(
    this.type,
    this.message, {
    this.detail,
    this.statusCode,
    this.code,
    this.params,
  });

  final AppErrorType type;

  /// 稳定的错误标识（例如 `ai.outbound_blocked`）。
  ///
  /// 为什么需要它：`message` 是**某一时刻某种语言**的文案，直接展示会在
  /// 语言切换后保留旧语言。带 [code] 的异常在展示时按当前语言重新取文案
  /// （见 [userMessageOf]），`message` 仅作为没有对应翻译时的兜底与日志内容。
  final String? code;

  /// 错误文案的占位符参数（例如状态码、数量），不包含任何敏感数据。
  final Map<String, Object?>? params;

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
      'AppException(${type.name}${code == null ? '' : '/$code'}): '
      '$message${detail == null ? '' : ' | $detail'}';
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
  }) : super(
         AppErrorType.database,
         message,
         detail: detail,
         code: switch (reason) {
           DatabaseVersionReason.downgrade =>
             AppErrorMessages.dbVersionDowngrade,
           DatabaseVersionReason.missingMigration =>
             AppErrorMessages.dbVersionMissingMigration,
         },
         params: <String, Object?>{
           'file': '$fileVersion',
           'code': '$codeVersion',
         },
       );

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
/// 规则：
/// 1. 带 [AppException.code] 的异常按**当前语言**取文案（[AppErrorMessages]）；
/// 2. 没有 code 或没有对应翻译时，退回异常自带的 `message`；
/// 3. 非 [AppException] 一律使用兜底文案，原始异常与堆栈只写日志。
///
/// 这里用 [AppL10n] 而不是 `context.l10n`，是为了让 DAO / 服务层调用方
/// 也能复用同一套逻辑；`AppL10n` 与界面语言由同一个解析结果同步，
/// 页面重建时会重新求值。
String userMessageOf(Object error, {String fallback = '操作失败，请稍后重试'}) {
  if (error is AppException) {
    final localized = AppErrorMessages.resolve(error.code, error.params);
    if (localized != null) return localized;
    return error.message;
  }
  return fallback;
}
