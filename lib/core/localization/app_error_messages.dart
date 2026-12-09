import '../localization/app_l10n.dart';

/// 业务错误标识 → 本地化文案。
///
/// 设计约束：
/// - 业务层（DAO / Repository / Domain Service）只抛出稳定的 [code]，
///   不持有 `BuildContext`，也不关心当前语言；
/// - UI 层通过 [userMessageOf]（或直接调用 [resolve]）在展示时取文案，
///   语言切换后重新求值即可得到新语言；
/// - 没有登记过 code 的异常保持原有 `message`，不会因为接入本地化而变成空白。
class AppErrorMessages {
  AppErrorMessages._();

  // ---------------------------------------------------------- 错误标识常量

  static const String aiOutboundBlocked = 'ai.outbound_blocked';
  static const String aiKeyInvalid = 'ai.key_invalid';
  static const String aiQuotaExhausted = 'ai.quota_exhausted';
  static const String aiRateLimited = 'ai.rate_limited';
  static const String aiEndpointNotFound = 'ai.endpoint_not_found';
  static const String aiServerUnavailable = 'ai.server_unavailable';
  static const String aiServerError = 'ai.server_error';
  static const String aiTimeout = 'ai.timeout';
  static const String aiNetwork = 'ai.network';
  static const String aiCancelled = 'ai.cancelled';
  static const String aiFailed = 'ai.failed';
  static const String aiBadResponse = 'ai.bad_response';
  static const String aiNoChoices = 'ai.no_choices';
  static const String aiEmptyStream = 'ai.empty_stream';
  static const String aiNoReply = 'ai.no_reply';
  static const String aiStreamNotSupported = 'ai.stream_not_supported';

  static const String dbVersionDowngrade = 'db.version_downgrade';
  static const String dbVersionMissingMigration =
      'db.version_missing_migration';

  static const String notificationInitFailed = 'notification.init_failed';
  static const String notificationScheduleFailed =
      'notification.schedule_failed';

  static const String mfaLocked = 'mfa.locked';
  static const String mfaSecretMissing = 'mfa.secret_missing';
  static const String mfaExportNeedsReauth = 'mfa.export_needs_reauth';
  static const String mfaExportSessionExpired = 'mfa.export_session_expired';
  static const String mfaReplaceInProgress = 'mfa.replace_in_progress';
  static const String mfaReplaceStale = 'mfa.replace_stale';
  static const String mfaAccountDeleted = 'mfa.account_deleted';
  static const String mfaSecretReplaceFailed = 'mfa.secret_replace_failed';
  static const String mfaParamCommitFailed = 'mfa.param_commit_failed';

  /// 按 code 取本地化文案；未登记时返回 `null`，由调用方回退到原 message。
  static String? resolve(String? code, Map<String, Object?>? params) {
    if (code == null || code.isEmpty) return null;
    final l10n = AppL10n.strings;
    switch (code) {
      case aiOutboundBlocked:
        return l10n.errAiOutboundBlocked('${params?['kinds'] ?? ''}');
      case aiKeyInvalid:
        return l10n.errAiKeyInvalid;
      case aiQuotaExhausted:
        return l10n.errAiQuotaExhausted;
      case aiRateLimited:
        return l10n.errAiRateLimited;
      case aiEndpointNotFound:
        return l10n.errAiEndpointNotFound;
      case aiServerUnavailable:
        return l10n.errAiServerUnavailable('${params?['status'] ?? ''}');
      case aiServerError:
        return l10n.errAiServerError;
      case aiTimeout:
        return l10n.errAiTimeout;
      case aiNetwork:
        return l10n.errAiNetwork;
      case aiCancelled:
        return l10n.errAiCancelled;
      case aiBadResponse:
        return l10n.errAiBadResponse;
      case aiNoChoices:
        return l10n.errAiNoChoices;
      case aiEmptyStream:
        return l10n.errAiEmptyStream;
      case aiNoReply:
        return l10n.errAiNoReply;
      case aiStreamNotSupported:
        return l10n.errAiStreamNotSupported;
      case aiFailed:
        return l10n.errAiFailed;
      case dbVersionDowngrade:
        return l10n.errDbVersionDowngrade(
          '${params?['file'] ?? ''}',
          '${params?['code'] ?? ''}',
        );
      case dbVersionMissingMigration:
        return l10n.errDbVersionMissingMigration(
          '${params?['file'] ?? ''}',
          '${params?['code'] ?? ''}',
        );
      case notificationInitFailed:
        return l10n.notifInitFailed;
      case notificationScheduleFailed:
        return l10n.notifScheduleFailed;
      case mfaLocked:
        return l10n.errMfaLocked;
      case mfaSecretMissing:
        return l10n.errMfaSecretMissing;
      case mfaExportNeedsReauth:
        return l10n.errMfaExportNeedsReauth;
      case mfaExportSessionExpired:
        return l10n.errMfaExportSessionExpired;
      case mfaReplaceInProgress:
        return l10n.errMfaReplaceInProgress;
      case mfaReplaceStale:
        return l10n.errMfaReplaceStale;
      case mfaAccountDeleted:
        return l10n.errMfaAccountDeleted;
      case mfaSecretReplaceFailed:
        return l10n.errMfaSecretReplaceFailed;
      case mfaParamCommitFailed:
        return l10n.errMfaParamCommitFailed;
      default:
        return null;
    }
  }
}
