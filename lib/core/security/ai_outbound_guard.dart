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

  /// 敏感字段名（结构化数据里 key 本身即凭证，如 `{"password": "..."}`）。
  sensitiveField('敏感字段'),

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
      // 值只要求「非空白、非引号/分隔符」的连续片段：真实密码常含 @!#$ 等符号，
      // 仅限字母数字会把这类凭证漏掉（V3.4.1 修复）。
      r'\s*[:=]\s*["\u201c]?([^\s"\u201c\u201d,;]{8,})',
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

  /// 消息里**允许原样透传**的字段白名单。
  ///
  /// 这些字段是协议标识符或枚举值：模型靠 `tool_calls[].id` 与
  /// `tool_call_id` 把调用和结果配对，靠 `role`/`type`/`name` 判定语义。
  /// 一旦被脱敏改写，请求会直接失效，因此这里明确保留（R01）。
  static const Set<String> preservedMessageFields = <String>{
    'role',
    'tool_call_id',
    'id',
    'name',
    'type',
    'index',
    'model',
    'tool_choice',
    'finish_reason',
  };

  /// 结构化数据里「key 本身就是凭证」的字段名（归一化后比较）。
  static const Set<String> _sensitiveFieldNames = <String>{
    'password',
    'passwd',
    'pwd',
    'passphrase',
    'pin',
    'secret',
    'token',
    'apikey',
    'secretkey',
    'privatekey',
    'clientsecret',
    'authorization',
    'authheader',
    'accesstoken',
    'refreshtoken',
    'idtoken',
    'authtoken',
    'bearer',
    'credential',
    'credentials',
    'mfasecret',
    'totpsecret',
    'otpsecret',
    'sessionkey',
    'signingkey',
    'masterkey',
    'encryptionkey',
    'accesskey',
    'secretaccesskey',
    'apisecret',
    'secretvalue',
    'keystore',
  };

  /// 复合命名的后缀判定：`db_password`、`newPassword`、`github_token`。
  ///
  /// 只按**后缀**匹配，避免 `token_usage`、`icon_key`、`asset_key`
  /// 这类普通业务字段被误伤（R02 误伤约束）。
  static const List<String> _sensitiveFieldSuffixes = <String>[
    'password',
    'passwd',
    'passphrase',
    'secret',
    'secretkey',
    'apikey',
    'privatekey',
    'credentials',
    'authorization',
    'accesstoken',
    'refreshtoken',
  ];

  /// 字段名是否代表凭证。
  ///
  /// 归一化（小写 + 去掉 `_`/`-`/空格/点）后先做精确匹配，再做后缀匹配：
  /// - `task_id` / `asset_id` / `instance_id` / `sort_order` 不匹配；
  /// - `ip_address`、普通数字字段不参与，永远不会被替换。
  static bool isSensitiveFieldName(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    if (normalized.isEmpty) return false;
    if (_sensitiveFieldNames.contains(normalized)) return true;
    for (final suffix in _sensitiveFieldSuffixes) {
      if (normalized.length > suffix.length && normalized.endsWith(suffix)) {
        return true;
      }
    }
    return false;
  }

  /// 批量检查并脱敏消息列表，返回可直接发送的安全副本。
  ///
  /// 覆盖范围（R01）：
  /// - 普通消息内容（String）与多模态分段（`text` / `refusal`）；
  /// - System Prompt / 历史消息 / 用户当前输入（按 role 判定来源）；
  /// - `tool_calls[].function.arguments`（JSON 字符串，按结构脱敏）；
  /// - 旧协议 `function_call.arguments`；
  /// - 工具返回消息的 `content`（按 JSON 解析后脱敏，避免破坏格式）；
  /// - 厂商扩展字段：递归脱敏其中的字符串，保留结构。
  ///
  /// 白名单字段（[preservedMessageFields]）原样保留，保证 Tool Call ID、
  /// 工具名称与 tool 消息的对应关系不被脱敏破坏。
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
      final safeMessage = <String, dynamic>{};
      for (final entry in message.entries) {
        final key = entry.key;
        final value = entry.value;
        switch (key) {
          case 'content':
            safeMessage[key] = _sanitizeContent(value, origin, findings);
          case 'tool_calls':
            safeMessage[key] = _sanitizeToolCalls(value, origin, findings);
          case 'function_call':
            safeMessage[key] = _sanitizeFunctionObject(value, origin, findings);
          case 'refusal':
            safeMessage[key] = _sanitizeStructured(value, origin, findings);
          default:
            safeMessage[key] = preservedMessageFields.contains(key)
                ? value
                : _sanitizeStructured(value, origin, findings);
        }
      }
      safe.add(safeMessage);
    }
    return (messages: safe, findings: findings);
  }

  /// 工具定义（`tools`）脱敏。
  ///
  /// 只处理描述文本：`name` / `parameters` 是协议标识与 JSON Schema，
  /// 其中的属性名（例如 `api_key`）是**参数名而不是凭证值**，
  /// 按字段名脱敏会把 schema 改坏，导致模型无法生成合法参数。
  static List<Map<String, dynamic>>? sanitizeToolSchemas(
    List<Map<String, dynamic>>? tools,
  ) {
    if (tools == null || tools.isEmpty) return tools;
    return tools
        .map((tool) => _sanitizeToolSchema(tool) as Map<String, dynamic>)
        .toList(growable: false);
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

  /// 把 JSON 字符串脱敏后重新序列化，避免凭证藏在嵌套字段里。
  ///
  /// 与纯字符串替换的区别：**先解析再按字段名/字段值处理**，
  /// 因此不会把 `{"api_key":"sk-x"}` 改成非法 JSON（R02）。
  static String sanitizeJsonString(String raw) {
    return _sanitizeJsonString(raw, AiOutboundOrigin.toolResult, null);
  }

  // ------------------------------------------------------------ 内部实现

  /// 记录一次命中的同时返回脱敏文本。
  static String _record(
    String text,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (text.isEmpty) return text;
    final inspection = inspect(text, origin: origin);
    findings?.addAll(inspection.findings);
    return inspection.text;
  }

  static String _sanitizeJsonString(
    String raw,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    final trimmed = raw.trim();
    // 只有真正的对象/数组才按 JSON 处理：裸字符串解码后再编码会多出引号。
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      return _record(raw, origin, findings);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on Object {
      // 解析失败说明不是合法 JSON，退回纯文本检查（此时不存在破坏结构的问题）。
      return _record(raw, origin, findings);
    }
    final sanitized = _sanitizeJsonValue(
      decoded,
      origin: origin,
      findings: findings,
    );
    return jsonEncode(sanitized);
  }

  static void _addFinding(
    List<SensitiveFinding>? findings,
    SensitiveCredentialKind kind,
    String preview,
    AiOutboundOrigin origin,
  ) {
    findings?.add(
      SensitiveFinding(
        kind: kind,
        maskedPreview: preview,
        blocking: origin.blocksOnCredential,
        origin: origin,
      ),
    );
  }

  /// 结构化值脱敏：字段名与字段值同时检查（R02）。
  static Object? _sanitizeJsonValue(
    Object? value, {
    required AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
    int depth = 0,
  }) {
    // 嵌套过深（或恶意构造）时无法逐层安全检查：整体替换，拒绝原文外发。
    if (depth > 24) {
      if (value is String || value is Map || value is List) {
        _addFinding(
          findings,
          SensitiveCredentialKind.sensitiveField,
          '嵌套层级过深',
          origin,
        );
        return redacted;
      }
      return value;
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        // 字段值本身可能就是一段 JSON 文本（工具参数常见）。
        try {
          final nested = jsonDecode(trimmed);
          return jsonEncode(
            _sanitizeJsonValue(
              nested,
              origin: origin,
              findings: findings,
              depth: depth + 1,
            ),
          );
        } on Object {
          // 不是合法 JSON，按普通文本处理。
        }
      }
      return _record(value, origin, findings);
    }
    if (value is Map) {
      final safe = <String, Object?>{};
      for (final entry in value.entries) {
        final key = '${entry.key}';
        if (isSensitiveFieldName(key)) {
          // 字段名即凭证：直接替换值，不再解析内容（避免原文残留）。
          _addFinding(
            findings,
            SensitiveCredentialKind.sensitiveField,
            maskPreview(key),
            origin,
          );
          safe[key] = redacted;
          continue;
        }
        safe[key] = _sanitizeJsonValue(
          entry.value,
          origin: origin,
          findings: findings,
          depth: depth + 1,
        );
      }
      return safe;
    }
    if (value is List) {
      return value
          .map(
            (item) => _sanitizeJsonValue(
              item,
              origin: origin,
              findings: findings,
              depth: depth + 1,
            ),
          )
          .toList(growable: false);
    }
    // 数字 / 布尔 / null 原样保留：实例 ID、任务 ID、IP、普通业务数字
    // 都在这里，不能被字符串替换误伤。
    return value;
  }

  /// 通用结构化脱敏（不按字段名判定，只递归检查字符串值）。
  static Object? _sanitizeStructured(
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (value is String) return _record(value, origin, findings);
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _sanitizeStructured(entry.value, origin, findings),
      };
    }
    if (value is List) {
      return value
          .map((item) => _sanitizeStructured(item, origin, findings))
          .toList(growable: false);
    }
    return value;
  }

  /// 消息 `content`：字符串 / 多模态分段数组。
  static Object? _sanitizeContent(
    Object? content,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (content == null) return null;
    if (content is String) {
      // 工具返回内容通常是 JSON 文本，按结构脱敏才不会破坏格式。
      return origin == AiOutboundOrigin.toolResult
          ? _sanitizeJsonString(content, origin, findings)
          : _record(content, origin, findings);
    }
    if (content is List) {
      return content
          .map((part) => _sanitizeContentPart(part, origin, findings))
          .toList(growable: false);
    }
    return _sanitizeStructured(content, origin, findings);
  }

  static Object? _sanitizeContentPart(
    Object? part,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (part is! Map) return _sanitizeStructured(part, origin, findings);
    final safe = <String, Object?>{};
    for (final entry in part.entries) {
      final key = '${entry.key}';
      final value = entry.value;
      if (key == 'type') {
        // 分段类型（text / image_url / input_audio）是协议枚举。
        safe[key] = value;
        continue;
      }
      if (key == 'text') {
        if (value is String) {
          safe[key] = _record(value, origin, findings);
        } else if (value is Map && value['value'] is String) {
          safe[key] = <String, Object?>{
            for (final item in value.entries) '${item.key}': item.value,
            'value': _record('${value['value']}', origin, findings),
          };
        } else {
          safe[key] = _sanitizeStructured(value, origin, findings);
        }
        continue;
      }
      safe[key] = _sanitizeStructured(value, origin, findings);
    }
    return safe;
  }

  /// `tool_calls` 数组：保留 id / type / index 与函数名，只脱敏参数。
  static Object? _sanitizeToolCalls(
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (value is! List) return _sanitizeStructured(value, origin, findings);
    return value
        .map((item) {
          if (item is! Map) {
            return _sanitizeStructured(item, origin, findings);
          }
          final safe = <String, Object?>{};
          for (final entry in item.entries) {
            final key = '${entry.key}';
            if (key == 'function') {
              safe[key] = _sanitizeFunctionObject(
                entry.value,
                origin,
                findings,
              );
              continue;
            }
            safe[key] = preservedMessageFields.contains(key)
                ? entry.value
                : _sanitizeStructured(entry.value, origin, findings);
          }
          return safe;
        })
        .toList(growable: false);
  }

  /// `function` 对象（新协议 tool_calls 内的 function，及旧协议 function_call）。
  static Object? _sanitizeFunctionObject(
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (value is! Map) return _sanitizeStructured(value, origin, findings);
    final safe = <String, Object?>{};
    for (final entry in value.entries) {
      final key = '${entry.key}';
      final raw = entry.value;
      if (key == 'name') {
        // 工具名称必须原样保留，否则模型侧无法识别调用。
        safe[key] = raw;
        continue;
      }
      if (key == 'arguments') {
        safe[key] = raw is String
            ? _sanitizeJsonString(raw, origin, findings)
            : _sanitizeStructured(raw, origin, findings);
        continue;
      }
      safe[key] = _sanitizeStructured(raw, origin, findings);
    }
    return safe;
  }

  /// 工具 schema：只脱敏 `description` 文本，保留 name / parameters 结构。
  ///
  /// 必须递归（`function.description`、`parameters.*.description` 都在多层里），
  /// 但**不能**按字段名脱敏：`parameters.properties.api_key` 里的 `api_key`
  /// 是参数名，它的值是类型声明（`string`），清掉会让模型无法生成合法参数。
  static Object? _sanitizeToolSchema(
    Object? value, {
    bool inDescription = false,
  }) {
    if (value is String) {
      if (!inDescription) return value;
      return inspect(value, origin: AiOutboundOrigin.businessData).text;
    }
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _sanitizeToolSchema(
            entry.value,
            inDescription: '${entry.key}' == 'description',
          ),
      };
    }
    if (value is List) {
      return value
          .map(
            (item) => _sanitizeToolSchema(item, inDescription: inDescription),
          )
          .toList(growable: false);
    }
    return value;
  }
}
