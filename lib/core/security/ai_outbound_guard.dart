import 'dart:convert';

/// AI 出站数据的来源。
///
/// 不同来源采取不同策略：用户亲手输入的内容默认**阻止发送**（提示用户移除），
/// 系统生成的业务数据只做**脱敏**，避免整个识别/查询流程直接失败。
enum AiOutboundOrigin {
  /// 用户当前输入（聊天输入框）。
  userInput,

  /// 历史对话（用户或模型的历史消息）。
  history,

  /// System Prompt 中动态拼接的业务数据。
  systemPrompt,

  /// 业务数据（OCR 文本、知识库内容、任务摘要）。
  businessData,

  /// Tool Calling 的返回值。
  toolResult;

  /// 是否面向用户直接输入（需要阻止而不是静默脱敏）。
  bool get isUserAuthored =>
      this == AiOutboundOrigin.userInput || this == AiOutboundOrigin.history;

  /// 是否必须阻止发送。
  ///
  /// 只有「用户当前输入」会阻止：历史消息若含凭证，脱敏即可继续对话，
  /// 否则用户会陷入「无法发送任何消息」的死锁。
  bool get blocksOnCredential => this == AiOutboundOrigin.userInput;

  String get label {
    switch (this) {
      case AiOutboundOrigin.userInput:
        return '用户输入';
      case AiOutboundOrigin.history:
        return '历史对话';
      case AiOutboundOrigin.systemPrompt:
        return '系统提示';
      case AiOutboundOrigin.businessData:
        return '业务数据';
      case AiOutboundOrigin.toolResult:
        return '工具结果';
    }
  }
}

/// 检测到的凭证类型。
enum SensitiveCredentialKind {
  /// `otpauth://` 验证器链接（内含密钥）。
  otpauthUri('otpauth 链接'),

  /// MFA/TOTP 密钥字段。
  mfaSecret('MFA 密钥'),

  /// 私钥文件内容。
  privateKey('私钥'),

  /// Authorization 请求头内容。
  authorizationHeader('Authorization 头'),

  /// JWT 令牌。
  jwt('JWT'),

  /// 云厂商 / 平台 API Key。
  apiKey('API Key'),

  /// 通用 secret / token / password 赋值。
  secretAssignment('密钥配置'),

  /// 动态验证码。
  otpCode('动态验证码');

  const SensitiveCredentialKind(this.label);

  final String label;
}

/// 一条敏感命中记录。
///
/// [maskedPreview] 只保留少量首尾字符，**不包含**原始凭证。
class SensitiveFinding {
  const SensitiveFinding({
    required this.kind,
    required this.maskedPreview,
    required this.blocking,
    required this.origin,
  });

  final SensitiveCredentialKind kind;
  final String maskedPreview;
  final bool blocking;
  final AiOutboundOrigin origin;

  @override
  String toString() => '${kind.label}($maskedPreview)';
}

/// 一次检查的结果。
class AiOutboundInspection {
  const AiOutboundInspection({
    required this.originalLength,
    required this.text,
    required this.findings,
  });

  final int originalLength;

  /// 脱敏后的文本（可直接发送）。
  final String text;
  final List<SensitiveFinding> findings;

  bool get hasFindings => findings.isNotEmpty;

  /// 是否必须阻止发送。
  bool get blocked => findings.any((item) => item.blocking);

  Set<SensitiveCredentialKind> get kinds =>
      findings.map((item) => item.kind).toSet();

  /// 面向用户的阻止原因（不含任何真实凭证）。
  String? get blockedReason {
    if (!blocked) return null;
    final labels = kinds.map((kind) => kind.label).join('、');
    return '内容中包含疑似认证凭证（$labels），为避免凭证泄露已阻止发送。'
        '请移除相关链接、密钥或私钥后重试。';
  }
}

/// AI 出站数据安全检查。
///
/// 安全边界（V3.3.1）：
/// 1. 不依赖单一正则：多类凭证分别匹配，并区分「普通数字」与「动态验证码」；
/// 2. 所有发送到模型的消息都经过 [sanitizeMessages]，包括聊天历史、
///    System Prompt、OCR 业务数据与工具返回值；
/// 3. 用户输入命中明确凭证时阻止发送；系统数据只脱敏并记录类型；
/// 4. API Key 只作为 HTTP Authorization 头由客户端携带，
///    不进入消息正文、工具结果或日志；
/// 5. 日志只输出凭证类型与数量，不输出任何片段原文。
class AiOutboundGuard {
  AiOutboundGuard._();

  /// 脱敏占位符。
  static const String redacted = '[已脱敏]';

  /// 仅用于展示与日志的安全预览：只保留长度信息。
  static String maskPreview(String value) => '已屏蔽(len=${value.length})';

  /// 检查并脱敏一段文本。
  static AiOutboundInspection inspect(
    String text, {
    AiOutboundOrigin origin = AiOutboundOrigin.businessData,
  }) {
    if (text.isEmpty) {
      return AiOutboundInspection(
        originalLength: 0,
        text: text,
        findings: const <SensitiveFinding>[],
      );
    }

    var output = text;
    final findings = <SensitiveFinding>[];
    final blocking = origin.blocksOnCredential;

    void apply(
      RegExp pattern,
      SensitiveCredentialKind kind,
      String Function(Match match) replace, {
      bool canBlock = true,
    }) {
      final matches = pattern.allMatches(output).toList(growable: false);
      if (matches.isEmpty) return;
      for (final match in matches) {
        findings.add(
          SensitiveFinding(
            kind: kind,
            maskedPreview: maskPreview(match.group(0) ?? ''),
            blocking: canBlock && blocking,
            origin: origin,
          ),
        );
      }
      // 只替换最后一次匹配前的文本会复杂化实现，这里整体替换（幂等）。
      output = output.replaceAllMapped(pattern, replace);
    }

    // 1. 验证器链接：任何来源都必须处理，绝不外发。
    apply(
      RegExp(r'otpauth://[^\s]+', caseSensitive: false),
      SensitiveCredentialKind.otpauthUri,
      (_) => '[已屏蔽的验证器链接]',
    );

    // 2. 私钥内容（PEM 块）。
    apply(
      RegExp(
        r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----',
      ),
      SensitiveCredentialKind.privateKey,
      (_) => '[已屏蔽的私钥]',
    );

    // 3. Authorization 头（Bearer / Basic）。
    apply(
      RegExp(
        r'\b(?:proxy-)?authorization\b\s*[:=]\s*(?:bearer|basic|token)\s+[A-Za-z0-9._\-+/=]{8,}',
        caseSensitive: false,
      ),
      SensitiveCredentialKind.authorizationHeader,
      (_) => 'Authorization: [已脱敏]',
    );

    // 4. JWT：三段式 base64url。
    apply(
      RegExp(
        r'\beyJ[A-Za-z0-9_\-]{6,}\.[A-Za-z0-9_\-]{6,}\.[A-Za-z0-9_\-]{6,}',
      ),
      SensitiveCredentialKind.jwt,
      (_) => '[已屏蔽的 JWT]',
    );

    // 5. 常见云厂商 / 平台 API Key 前缀。
    apply(
      RegExp(
        r'\b(?:sk-[A-Za-z0-9_\-]{16,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{16,}|xox[abprs]-[A-Za-z0-9\-]{10,})',
      ),
      SensitiveCredentialKind.apiKey,
      (_) => '[已屏蔽的 API Key]',
    );

    // 6. 密钥字段赋值：区分 MFA 密钥与通用 secret。
    final assignment = RegExp(
      r'(totp[_-]?secret|mfa[_-]?secret|otp[_-]?secret|api[_-]?key|apikey|access[_-]?token|auth[_-]?token|client[_-]?secret|secret[_-]?key|secret|password|passwd|pwd)'
      r'\s*[:=]\s*["\u201c]?([A-Za-z0-9_\-\.\+/]{8,})',
      caseSensitive: false,
    );
    final assignmentMatches = assignment
        .allMatches(output)
        .toList(growable: false);
    if (assignmentMatches.isNotEmpty) {
      for (final match in assignmentMatches) {
        final key = (match.group(1) ?? '').toLowerCase();
        final isMfa =
            key.contains('totp') || key.contains('mfa') || key.contains('otp');
        findings.add(
          SensitiveFinding(
            kind: isMfa
                ? SensitiveCredentialKind.mfaSecret
                : SensitiveCredentialKind.secretAssignment,
            maskedPreview: maskPreview(match.group(0) ?? ''),
            blocking: blocking,
            origin: origin,
          ),
        );
      }
      output = output.replaceAllMapped(
        assignment,
        (match) => '${match.group(1)}=$redacted',
      );
    }

    // 7. 动态验证码：必须有「验证码 / OTP」等上下文，
    //    避免把 IP、资产 ID、业务数字误判为凭证。
    apply(
      RegExp(
        r'(验证码|动态码|动态密码|one[-\s]?time\s+code|verification\s+code|\botp\b)'
        r'[^0-9]{0,12}(\d{6,8})\b',
        caseSensitive: false,
      ),
      SensitiveCredentialKind.otpCode,
      (match) => '${match.group(1)}${'•' * (match.group(2) ?? '').length}',
      // 验证码本身不足以阻止对话，遮蔽即可。
      canBlock: false,
    );

    return AiOutboundInspection(
      originalLength: text.length,
      text: output,
      findings: List<SensitiveFinding>.unmodifiable(findings),
    );
  }

  /// 按消息角色判定来源。
  static AiOutboundOrigin originOfRole(
    String? role, {
    AiOutboundOrigin userOrigin = AiOutboundOrigin.userInput,
  }) {
    switch (role) {
      case 'system':
        return AiOutboundOrigin.systemPrompt;
      case 'tool':
        return AiOutboundOrigin.toolResult;
      case 'user':
        return userOrigin;
      case 'assistant':
        return AiOutboundOrigin.history;
      default:
        return AiOutboundOrigin.businessData;
    }
  }

  /// 批量检查并脱敏消息列表，返回可直接发送的安全副本。
  static ({
    List<Map<String, dynamic>> messages,
    List<SensitiveFinding> findings,
  })
  sanitizeMessages(
    List<Map<String, dynamic>> messages, {
    AiOutboundOrigin userOrigin = AiOutboundOrigin.userInput,
  }) {
    final safe = <Map<String, dynamic>>[];
    final findings = <SensitiveFinding>[];
    for (final message in messages) {
      final origin = originOfRole(
        message['role'] as String?,
        userOrigin: userOrigin,
      );
      final content = message['content'];
      if (content is String) {
        final inspection = inspect(content, origin: origin);
        findings.addAll(inspection.findings);
        safe.add(<String, dynamic>{...message, 'content': inspection.text});
        continue;
      }
      if (content is List) {
        final parts = <Object?>[];
        var changed = false;
        for (final part in content) {
          if (part is Map) {
            final map = part.map((key, value) => MapEntry('$key', value));
            final text = map['text'];
            if (text is String) {
              final inspection = inspect(text, origin: origin);
              findings.addAll(inspection.findings);
              if (inspection.text != text) changed = true;
              map['text'] = inspection.text;
            }
            parts.add(map);
          } else {
            parts.add(part);
          }
        }
        safe.add(
          changed ? <String, dynamic>{...message, 'content': parts} : message,
        );
        continue;
      }
      safe.add(message);
    }
    return (messages: safe, findings: findings);
  }

  /// 工具返回值：只脱敏，不阻止（否则会中断整个对话）。
  static String sanitizeToolResult(String jsonPayload) {
    return inspect(jsonPayload, origin: AiOutboundOrigin.toolResult).text;
  }

  /// 业务数据（OCR / 知识库 / 任务摘要）脱敏。
  static String sanitizeBusinessData(String text) {
    return inspect(text, origin: AiOutboundOrigin.businessData).text;
  }

  /// 供日志使用：只输出类型与数量。
  static String describeFindings(List<SensitiveFinding> findings) {
    if (findings.isEmpty) return '无';
    final counts = <String, int>{};
    for (final item in findings) {
      final key = item.kind.label;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts.entries
        .map((entry) => '${entry.key}×${entry.value}')
        .join('、');
  }

  /// 把 JSON 字符串按值递归脱敏，避免凭证藏在嵌套字段里。
  static String sanitizeJsonString(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      return sanitizeBusinessData(raw);
    }
    final sanitized = _sanitizeValue(decoded);
    return jsonEncode(sanitized);
  }

  static Object? _sanitizeValue(Object? value) {
    if (value is String) {
      return inspect(value, origin: AiOutboundOrigin.toolResult).text;
    }
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _sanitizeValue(entry.value),
      };
    }
    if (value is List) {
      return value.map(_sanitizeValue).toList(growable: false);
    }
    return value;
  }
}
