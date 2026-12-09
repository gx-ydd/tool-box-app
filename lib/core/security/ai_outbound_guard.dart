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
/// 安全边界（V3.3.1 / V3.4.2）：
/// 1. 不依赖单一正则：多类凭证分别匹配，并区分「普通数字」与「动态验证码」；
/// 2. 所有发送到模型的消息都经过 [sanitizeMessages]，包括聊天历史、
///    System Prompt、OCR 业务数据与工具返回值；
/// 3. 用户输入命中明确凭证时阻止发送；系统数据只脱敏并记录类型；
/// 4. API Key 只作为 HTTP Authorization 头由客户端携带，
///    不进入消息正文、工具结果或日志；
/// 5. 日志只输出凭证类型与数量，不输出任何片段原文；
/// 6. 结构化内容（JSON 对象/数组、Markdown 代码块里的 JSON、工具参数、
///    厂商扩展字段、Schema 实际值）走同一套字段级检查，处理后仍是合法 JSON。
///
/// **能力边界（不要对外宣称更强）**：这里识别的是「已知形状」的凭证
/// ——验证器链接、PEM 私钥、Bearer/Basic 头、JWT、常见厂商 Key 前缀、
/// 敏感字段名、常见赋值格式。自定义/私有格式、加密后的凭证、图片里的文字
/// 都不在识别范围内；未命中的内容会被原样外发。
class AiOutboundGuard {
  AiOutboundGuard._();

  /// 脱敏占位符。
  static const String redacted = '[已脱敏]';

  /// 仅用于展示与日志的安全预览：只保留长度信息。
  static String maskPreview(String value) => '已屏蔽(len=${value.length})';

  /// 检查并脱敏一段文本。
  ///
  /// 统一入口：结构化片段（JSON 对象/数组）按字段名 + 字段值检查，
  /// 纯文本片段才走模式扫描。这样「聊天里粘贴的 JSON」与「工具参数 JSON」
  /// 走的是同一套规则，不会出现两套互相不一致的脱敏实现（F01/F02）。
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
    final findings = <SensitiveFinding>[];
    final output = _sanitizeText(text, origin, findings);
    return AiOutboundInspection(
      originalLength: text.length,
      text: output,
      findings: List<SensitiveFinding>.unmodifiable(findings),
    );
  }

  /// 纯文本模式扫描：只处理非结构化片段。
  static String _scanText(
    String text,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (text.isEmpty) return text;

    var output = text;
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
        findings?.add(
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
    //
    // 覆盖 JSON / YAML / .env / 配置文件 / 命令行四种写法（V3.4.2）：
    // - 键名可被引号包裹：`"api_key": "..."`；
    // - 值可被引号包裹并包含空格、单引号等特殊符号：
    //   `password: 'my secret pass'`、`PWD="a b#c"`；
    // - 未加引号时退回「非空白连续片段」，兼容 `export TOKEN=abc`。
    // 用非捕获组包住备选分支：否则分组编号整体后移，
    // `\3` 会指向分隔符而不是引号，带引号的值永远匹配不到（V3.4.2）。
    const assignmentKeys =
        r'(?:totp[_-]?secret|mfa[_-]?secret|otp[_-]?secret|api[_-]?key|apikey|access[_-]?token|auth[_-]?token|client[_-]?secret|secret[_-]?key|secret|password|passwd|pwd)';

    void recordAssignment(RegExpMatch match) {
      final key = (match.group(1) ?? '').toLowerCase();
      final isMfa =
          key.contains('totp') || key.contains('mfa') || key.contains('otp');
      findings?.add(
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

    // 6a. 引号包裹的值：不按空白截断，避免带空格的密码只被遮住一半。
    //     `\u0027` 是单引号，避免在 Dart 字符串里反复转义。
    final quotedAssignment = RegExp(
      '($assignmentKeys)["\u0027]?(\\s*[:=]\\s*)(["\u0027])([^"\u0027\\r\\n]{6,})\\3',
      caseSensitive: false,
    );
    final quotedMatches = quotedAssignment
        .allMatches(output)
        .toList(growable: false);
    if (quotedMatches.isNotEmpty) {
      quotedMatches.forEach(recordAssignment);
      output = output.replaceAllMapped(
        quotedAssignment,
        (match) =>
            '${match.group(1)}${match.group(2)}'
            '${match.group(3)}$redacted${match.group(3)}',
      );
    }

    // 6b. 未加引号的值：长度门槛抑制 `password: true` 这类误判。
    final assignment = RegExp(
      '($assignmentKeys)["\u0027]?(\\s*[:=]\\s*)'
      r'([^\s"\u201c\u201d,;\u0027]{8,})',
      caseSensitive: false,
    );
    final assignmentMatches = assignment
        .allMatches(output)
        .toList(growable: false);
    if (assignmentMatches.isNotEmpty) {
      assignmentMatches.forEach(recordAssignment);
      output = output.replaceAllMapped(
        assignment,
        (match) => '${match.group(1)}${match.group(2)}$redacted',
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

    return output;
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
  ///
  /// 注意：白名单只说明「这个位置是协议标识」，不说明「它的内容一定安全」。
  /// 取值前还必须通过类型/格式/凭证特征校验（[preservedMessageFields] 只是
  /// 第一道门），校验不通过一律按普通内容脱敏（V3.4.2 / F02）。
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

  /// 协议标识允许的字符集与长度：工具名、tool_call_id、消息 id 都是这类形状。
  ///
  /// 带空白的「标识」不可能是真的协议字段，只可能是塞进来的自由文本。
  static final RegExp _identifierPattern = RegExp(
    r'^[A-Za-z0-9][A-Za-z0-9_.:\-]{0,127}$',
  );

  /// 合法的消息角色枚举；其它取值说明字段被当成了自由文本容器。
  static const Set<String> _protocolRoles = <String>{
    'system',
    'developer',
    'user',
    'assistant',
    'tool',
    'function',
  };

  /// `tool_choice` 允许的字符串枚举。
  static const Set<String> _toolChoiceValues = <String>{
    'none',
    'auto',
    'required',
  };

  /// JSON Schema 中「是实际值而不是声明」的键：默认值、示例都是真实数据。
  static const Set<String> _schemaValueKeys = <String>{
    'default',
    'example',
    'examples',
    'const',
  };

  /// 结构化检查的最大嵌套深度。
  static const int _maxDepth = 24;

  /// 单段结构化内容的最大字符数。超过后不再解析，改用文本扫描，
  /// 避免用户粘贴超大 JSON 时长时间阻塞发送流程。
  static const int _maxStructuredChars = 256 * 1024;

  /// 单次结构化检查的节点上限，抑制「一层数组套十万个键」的构造输入。
  static const int _maxStructuredNodes = 20000;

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
            safeMessage[key] = _sanitizeJsonValue(
              value,
              origin: origin,
              findings: findings,
            );
          default:
            final protocol = _preservedProtocolValue(
              key,
              value,
              origin,
              findings,
            );
            safeMessage[key] = protocol != null
                ? protocol.value
                : _sanitizeJsonValue(value, origin: origin, findings: findings);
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
    return _scanText(text, origin, findings);
  }

  static String _sanitizeJsonString(
    String raw,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    final decoded = _tryDecodeJson(raw.trim());
    // 不是合法 JSON：退回文本扫描（此时不存在「破坏结构」的问题）。
    if (decoded == null) return _sanitizeText(raw, origin, findings);
    final sanitized = _sanitizeJsonValue(
      decoded.value,
      origin: origin,
      findings: findings,
    );
    return jsonEncode(sanitized);
  }

  /// 解析 JSON 对象/数组；标量与非法内容返回 `null`。
  static _JsonCandidate? _tryDecodeJson(String text) {
    if (text.length < 2 || text.length > _maxStructuredChars) return null;
    if (!text.startsWith('{') && !text.startsWith('[')) return null;
    try {
      final value = jsonDecode(text);
      if (value is Map || value is List) return _JsonCandidate(value);
    } on Object {
      return null;
    }
    return null;
  }

  /// 文本检查：先识别其中的 JSON，再对剩余文本做模式扫描。
  ///
  /// 为什么不能对整段文本直接跑正则：`{"password":"x"}` 被正则替换后
  /// 会变成 `{"password=[已脱敏]"}` 这种既非法又难读的内容（V3.4.2 / F01）。
  /// 因此先按「结构化 / 纯文本」切段，结构化段走字段级脱敏，纯文本段才走正则。
  static String _sanitizeText(
    String text,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (text.isEmpty) return text;

    // 整段就是 JSON：最常见（工具参数、工具返回、用户粘贴的配置）。
    final whole = _tryDecodeJson(text.trim());
    if (whole != null) {
      return jsonEncode(
        _sanitizeJsonValue(whole.value, origin: origin, findings: findings),
      );
    }

    final buffer = StringBuffer();
    var cursor = 0;
    while (cursor < text.length) {
      final start = _nextStructuredStart(text, cursor);
      if (start < 0) {
        buffer.write(_record(text.substring(cursor), origin, findings));
        break;
      }
      if (start > cursor) {
        buffer.write(_record(text.substring(cursor, start), origin, findings));
      }
      final end = _structuredEnd(text, start);
      if (end <= start) {
        // 括号没有闭合（或超出大小上限）：剩余部分按纯文本扫描。
        buffer.write(_record(text.substring(start), origin, findings));
        break;
      }
      final candidate = text.substring(start, end);
      final decoded = _tryDecodeJson(candidate);
      if (decoded == null) {
        // `[链接](url)`、`{占位符}` 这类片段不是 JSON，按文本处理。
        buffer.write(_record(candidate, origin, findings));
      } else {
        buffer.write(
          jsonEncode(
            _sanitizeJsonValue(
              decoded.value,
              origin: origin,
              findings: findings,
            ),
          ),
        );
      }
      cursor = end;
    }
    return buffer.toString();
  }

  /// 下一个可能是 JSON 起始的位置（`{` 或 `[`）。
  static int _nextStructuredStart(String text, int from) {
    final object = text.indexOf('{', from);
    final array = text.indexOf('[', from);
    if (object < 0) return array;
    if (array < 0) return object;
    return object < array ? object : array;
  }

  /// 从 [start] 处的括号开始找配对的结束位置（返回结束下标 +1）。
  ///
  /// 只做括号配对与字符串转义处理，不校验 JSON 语义：
  /// 真正的合法性交给 [jsonDecode] 判断，避免维护第二套解析器。
  static int _structuredEnd(String text, int start) {
    final limit = start + _maxStructuredChars < text.length
        ? start + _maxStructuredChars
        : text.length;
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var index = start; index < limit; index++) {
      final unit = text.codeUnitAt(index);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (unit == 0x5C) {
          escaped = true;
        } else if (unit == 0x22) {
          inString = false;
        }
        continue;
      }
      if (unit == 0x22) {
        inString = true;
        continue;
      }
      if (unit == 0x7B || unit == 0x5B) {
        depth++;
        continue;
      }
      if (unit == 0x7D || unit == 0x5D) {
        depth--;
        if (depth == 0) return index + 1;
      }
    }
    return -1;
  }

  /// 协议标识字段的「必要豁免」：只有类型、形状与凭证特征都通过才原样保留。
  ///
  /// 之前按字段名直接信任 `id`/`name`，等于给任意内容开了后门：
  /// 只要把它塞进 `{"id": "..."}` 就能绕过检查（V3.4.2 / F02）。
  static _ProtocolValue? _preservedProtocolValue(
    String key,
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (!preservedMessageFields.contains(key)) return null;
    switch (key) {
      case 'role':
        if (value is String && _protocolRoles.contains(value.toLowerCase())) {
          return _ProtocolValue(value);
        }
        return null;
      case 'index':
        if (value is int) return _ProtocolValue(value);
        return null;
      case 'tool_choice':
        if (value is String && _toolChoiceValues.contains(value)) {
          return _ProtocolValue(value);
        }
        return null;
      case 'id':
      case 'tool_call_id':
      case 'name':
      case 'type':
      case 'model':
      case 'finish_reason':
        final identifier = _protocolIdentifier(value, origin, findings);
        return identifier == null ? null : _ProtocolValue(identifier);
      default:
        return null;
    }
  }

  /// 校验协议标识：必须是短标识形状，且自身不含凭证特征。
  ///
  /// 返回 `null` 表示「不能原样外发」，由调用方退回结构化脱敏。
  static String? _protocolIdentifier(
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (value is! String) return null;
    if (value.isEmpty || !_identifierPattern.hasMatch(value)) return null;
    final probe = inspect(value, origin: origin);
    if (probe.hasFindings) {
      findings?.addAll(probe.findings);
      return null;
    }
    return value;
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

  /// 结构化值脱敏：**字段名与字段值同时检查**（R02 / F02 唯一实现）。
  ///
  /// 所有结构化入口（消息内容、工具参数、工具返回、厂商扩展字段、
  /// 多模态分段、Schema 实际值）最终都走这里，避免多套规则互相不一致。
  static Object? _sanitizeJsonValue(
    Object? value, {
    required AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
    int depth = 0,
    _SanitizeBudget? budget,
  }) {
    final counter = budget ?? _SanitizeBudget();
    // 嵌套过深 / 节点过多时无法逐层安全检查：整体替换，拒绝原文外发。
    if (depth > _maxDepth || counter.nodes > _maxStructuredNodes) {
      if (value is String || value is Map || value is List) {
        _addFinding(
          findings,
          SensitiveCredentialKind.sensitiveField,
          '结构过深或过大',
          origin,
        );
        return redacted;
      }
      return value;
    }
    counter.nodes++;
    if (value is String) {
      // 字段值本身可能就是一段 JSON 文本（工具参数常见）。
      final nested = _tryDecodeJson(value.trim());
      if (nested != null) {
        return jsonEncode(
          _sanitizeJsonValue(
            nested.value,
            origin: origin,
            findings: findings,
            depth: depth + 1,
            budget: counter,
          ),
        );
      }
      // 普通文本仍要识别其中内嵌的 JSON（例如「配置如下：{...}」）。
      return _sanitizeText(value, origin, findings);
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
          budget: counter,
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
              budget: counter,
            ),
          )
          .toList(growable: false);
    }
    // 数字 / 布尔 / null 原样保留：实例 ID、任务 ID、IP、普通业务数字
    // 都在这里，不能被字符串替换误伤。
    if (value == null || value is num || value is bool) return value;
    // 未知类型（自定义对象、二进制等）无法做字段级检查：
    // 不猜测内容，直接安全降级为脱敏（F02-10）。
    _addFinding(
      findings,
      SensitiveCredentialKind.sensitiveField,
      '不支持的结构类型',
      origin,
    );
    return redacted;
  }

  /// 消息 `content`：字符串 / 多模态分段数组。
  ///
  /// 字符串统一走 [\_sanitizeText]：**普通聊天输入里的 JSON 同样会被识别**，
  /// 不再只有工具返回才按结构处理（V3.4.2 / F01）。
  static Object? _sanitizeContent(
    Object? content,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (content == null) return null;
    if (content is String) return _sanitizeText(content, origin, findings);
    if (content is List) {
      return content
          .map((part) => _sanitizeContentPart(part, origin, findings))
          .toList(growable: false);
    }
    if (content is Map) return _sanitizeContentPart(content, origin, findings);
    return _sanitizeJsonValue(content, origin: origin, findings: findings);
  }

  static Object? _sanitizeContentPart(
    Object? part,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (part is! Map) {
      return _sanitizeJsonValue(part, origin: origin, findings: findings);
    }
    final safe = <String, Object?>{};
    for (final entry in part.entries) {
      final key = '${entry.key}';
      final value = entry.value;
      if (key == 'type') {
        // 分段类型（text / image_url / input_audio）是协议枚举，
        // 但仍要校验类型与形状，不合格按普通内容处理。
        final identifier = _protocolIdentifier(value, origin, findings);
        safe[key] =
            identifier ??
            _sanitizeJsonValue(value, origin: origin, findings: findings);
        continue;
      }
      if (key == 'text') {
        if (value is String) {
          safe[key] = _sanitizeText(value, origin, findings);
        } else if (value is Map && value['value'] is String) {
          safe[key] = <String, Object?>{
            for (final item in value.entries)
              if (item.key != 'value') '${item.key}': item.value,
            'value': _sanitizeText('${value['value']}', origin, findings),
          };
        } else {
          safe[key] = _sanitizeJsonValue(
            value,
            origin: origin,
            findings: findings,
          );
        }
        continue;
      }
      safe[key] = _sanitizeJsonValue(value, origin: origin, findings: findings);
    }
    return safe;
  }

  /// `tool_calls` 数组：保留 id / type / index 与函数名，只脱敏参数。
  static Object? _sanitizeToolCalls(
    Object? value,
    AiOutboundOrigin origin,
    List<SensitiveFinding>? findings,
  ) {
    if (value is! List) {
      return _sanitizeJsonValue(value, origin: origin, findings: findings);
    }
    return value
        .map((item) {
          if (item is! Map) {
            return _sanitizeJsonValue(item, origin: origin, findings: findings);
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
            final protocol = _preservedProtocolValue(
              key,
              entry.value,
              origin,
              findings,
            );
            safe[key] = protocol != null
                ? protocol.value
                : _sanitizeJsonValue(
                    entry.value,
                    origin: origin,
                    findings: findings,
                  );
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
    if (value is! Map) {
      return _sanitizeJsonValue(value, origin: origin, findings: findings);
    }
    final safe = <String, Object?>{};
    for (final entry in value.entries) {
      final key = '${entry.key}';
      final raw = entry.value;
      if (key == 'name') {
        // 工具名称通常必须原样保留，否则模型侧无法识别调用；
        // 但名称里塞凭证时不能原样外发，改为脱敏（安全降级）。
        final identifier = _protocolIdentifier(raw, origin, findings);
        safe[key] = identifier ?? redacted;
        continue;
      }
      if (key == 'arguments') {
        safe[key] = raw is String
            ? _sanitizeJsonString(raw, origin, findings)
            : _sanitizeJsonValue(raw, origin: origin, findings: findings);
        continue;
      }
      safe[key] = _sanitizeJsonValue(raw, origin: origin, findings: findings);
    }
    return safe;
  }

  /// 工具 schema：脱敏描述文本与实际值，保留 name / parameters 结构与声明。
  ///
  /// 必须递归（`function.description`、`parameters.*.description` 都在多层里），
  /// 但**不能**按字段名脱敏：`parameters.properties.api_key` 里的 `api_key`
  /// 是参数名，它的值是类型声明（`string`），清掉会让模型无法生成合法参数。
  ///
  /// `default` / `example` / `examples` / `const` 是**实际值**而不是声明，
  /// 必须按结构化规则（字段名 + 字段值）检查（V3.4.2 / F02-8）。
  static Object? _sanitizeToolSchema(Object? value, {bool inText = false}) {
    if (value is String) {
      if (!inText) return value;
      return inspect(value, origin: AiOutboundOrigin.businessData).text;
    }
    if (value is Map) {
      final safe = <String, Object?>{};
      for (final entry in value.entries) {
        final key = '${entry.key}';
        if (key == 'description') {
          safe[key] = _sanitizeToolSchema(entry.value, inText: true);
          continue;
        }
        if (_schemaValueKeys.contains(key)) {
          safe[key] = _sanitizeJsonValue(
            entry.value,
            origin: AiOutboundOrigin.businessData,
          );
          continue;
        }
        safe[key] = _sanitizeToolSchema(entry.value);
      }
      return safe;
    }
    if (value is List) {
      return value
          .map((item) => _sanitizeToolSchema(item, inText: inText))
          .toList(growable: false);
    }
    return value;
  }
}

/// 解析成功的 JSON 候选值。
class _JsonCandidate {
  const _JsonCandidate(this.value);

  final Object? value;
}

/// 协议字段的保留结果。用包装类区分「不适用」与「值为 null」。
class _ProtocolValue {
  const _ProtocolValue(this.value);

  final Object value;
}

/// 单次结构化检查的节点预算。
class _SanitizeBudget {
  int nodes = 0;
}
