import '../../app/router/route_path.dart';
import 'feature_descriptor.dart';

/// 工作台功能注册表。
///
/// 单一事实来源：模块的基础定义（名称、图标、路由、分组）全部在此声明。
/// 数据库仅保存收藏、排序、隐藏等用户偏好，避免路由与图标重复存储。
class FeatureRegistry {
  FeatureRegistry._();

  // ------------------------------------------------------------ 模块 ID

  static const String pendingTasks = 'task.pending';
  static const String allTasks = 'task.all';
  static const String newTask = 'task.new';
  static const String calendar = 'task.calendar';
  static const String taskCategories = 'task.categories';
  static const String assetList = 'asset.list';
  static const String assetOcr = 'asset.ocr';
  static const String assetImport = 'asset.import';
  static const String notificationHealth = 'notification.health';
  static const String businessBackup = 'backup.business';

  static const String mfaAuthenticator = 'mfa.authenticator';
  static const String passwordGenerator = 'security.password';
  static const String hashTool = 'security.hash';
  static const String qrTool = 'security.qr';

  static const String sslCheck = 'network.ssl';
  static const String dnsQuery = 'network.dns';
  static const String tcpProbe = 'network.tcp';
  static const String httpProbe = 'network.http';
  static const String subnetCalc = 'network.subnet';

  static const String jsonTool = 'dev.json';
  static const String base64Tool = 'dev.base64';
  static const String urlTool = 'dev.url';
  static const String uuidTool = 'dev.uuid';
  static const String timestampTool = 'dev.timestamp';
  static const String cronTool = 'dev.cron';
  static const String jwtTool = 'dev.jwt';
  static const String regexTool = 'dev.regex';

  /// 全部注册模块，按分组与默认排序排列。
  static const List<FeatureDescriptor> all = <FeatureDescriptor>[
    // ---------------------------------------------------- 运维管理
    FeatureDescriptor(
      moduleId: pendingTasks,
      name: '当前待办',
      description: '全部未处理的运维任务',
      iconKey: 'checklist',
      group: FeatureGroup.operations,
      route: RoutePath.pending,
      sortOrder: 10,
      isCore: true,
      keywords: <String>['待办', '任务', '提醒'],
    ),
    FeatureDescriptor(
      moduleId: allTasks,
      name: '全部任务',
      description: '历史记录、搜索与筛选',
      iconKey: 'list',
      group: FeatureGroup.operations,
      route: RoutePath.allTasks,
      sortOrder: 20,
      keywords: <String>['历史', '记录', '搜索'],
    ),
    FeatureDescriptor(
      moduleId: newTask,
      name: '新增运维任务',
      description: '创建一次性或周期任务',
      iconKey: 'add_task',
      group: FeatureGroup.operations,
      route: RoutePath.taskNew,
      sortOrder: 30,
      isCore: true,
      keywords: <String>['新建', '任务'],
    ),
    FeatureDescriptor(
      moduleId: calendar,
      name: '运维日历',
      description: '按月查看每日运维任务',
      iconKey: 'calendar',
      group: FeatureGroup.operations,
      route: RoutePath.calendar,
      sortOrder: 40,
      keywords: <String>['日历', '月视图', '日程'],
    ),
    FeatureDescriptor(
      moduleId: assetList,
      name: 'IT 资产管理',
      description: '资产清单与到期时间',
      iconKey: 'assets',
      group: FeatureGroup.operations,
      route: RoutePath.assets,
      sortOrder: 50,
      isCore: true,
      keywords: <String>['资产', '服务器', '证书', '到期'],
    ),
    FeatureDescriptor(
      moduleId: assetOcr,
      name: 'OCR 智能识图',
      description: '本机识别截图文字并结构化',
      iconKey: 'ocr',
      group: FeatureGroup.operations,
      route: '${RoutePath.assetImport}?source=gallery',
      sortOrder: 60,
      keywords: <String>['ocr', '识别', '截图'],
    ),
    FeatureDescriptor(
      moduleId: assetImport,
      name: '资产智能导入',
      description: '拍照识别云资源并批量导入',
      iconKey: 'camera',
      group: FeatureGroup.operations,
      route: '${RoutePath.assetImport}?source=camera',
      sortOrder: 70,
      keywords: <String>['拍照', '导入', '批量'],
    ),
    FeatureDescriptor(
      moduleId: taskCategories,
      name: '任务分类管理',
      description: '维护任务分类与默认提醒',
      iconKey: 'category',
      group: FeatureGroup.operations,
      route: RoutePath.categories,
      sortOrder: 80,
      keywords: <String>['分类', '提醒策略'],
    ),
    FeatureDescriptor(
      moduleId: notificationHealth,
      name: '提醒健康检查',
      description: '权限、精确闹钟与调度校准',
      iconKey: 'health',
      group: FeatureGroup.operations,
      route: RoutePath.notificationHealth,
      sortOrder: 90,
      keywords: <String>['通知', '权限', '闹钟'],
    ),
    FeatureDescriptor(
      moduleId: businessBackup,
      name: '数据备份与恢复',
      description: '本地加密备份与合并恢复',
      iconKey: 'backup',
      group: FeatureGroup.operations,
      route: RoutePath.backup,
      sortOrder: 100,
      keywords: <String>['备份', '恢复', '导出'],
    ),

    // ---------------------------------------------------- 安全工具
    FeatureDescriptor(
      moduleId: mfaAuthenticator,
      name: '虚拟 MFA',
      description: '标准 TOTP 动态验证码',
      iconKey: 'mfa',
      group: FeatureGroup.security,
      route: RoutePath.mfa,
      sortOrder: 10,
      requiresAuthentication: true,
      isSensitive: true,
      isCore: true,
      keywords: <String>['mfa', 'totp', '验证码', '二次验证'],
    ),
    FeatureDescriptor(
      moduleId: passwordGenerator,
      name: '密码生成器',
      description: '密码学安全随机密码',
      iconKey: 'password',
      group: FeatureGroup.security,
      route: RoutePath.passwordGenerator,
      sortOrder: 20,
      isSensitive: true,
      keywords: <String>['密码', '随机', '生成'],
    ),
    FeatureDescriptor(
      moduleId: hashTool,
      name: '哈希计算',
      description: 'MD5 / SHA1 / SHA256 / SHA512',
      iconKey: 'hash',
      group: FeatureGroup.security,
      route: RoutePath.hashTool,
      sortOrder: 30,
      keywords: <String>['hash', '校验', '摘要'],
    ),
    FeatureDescriptor(
      moduleId: qrTool,
      name: '二维码工具',
      description: '生成与本机识别二维码',
      iconKey: 'qr',
      group: FeatureGroup.security,
      route: RoutePath.qrTool,
      sortOrder: 40,
      isSensitive: true,
      keywords: <String>['二维码', '扫码', 'qr'],
    ),

    // ---------------------------------------------------- 网络工具
    FeatureDescriptor(
      moduleId: sslCheck,
      name: 'SSL 证书检测',
      description: '证书到期、域名匹配与信任链',
      iconKey: 'certificate',
      group: FeatureGroup.network,
      route: RoutePath.sslTool,
      sortOrder: 10,
      requiresNetwork: true,
      keywords: <String>['ssl', 'tls', '证书', 'https'],
    ),
    FeatureDescriptor(
      moduleId: dnsQuery,
      name: 'DNS 查询',
      description: 'A / AAAA / CNAME / MX / TXT / NS',
      iconKey: 'dns',
      group: FeatureGroup.network,
      route: RoutePath.dnsTool,
      sortOrder: 20,
      requiresNetwork: true,
      keywords: <String>['dns', '解析', '域名'],
    ),
    FeatureDescriptor(
      moduleId: tcpProbe,
      name: 'TCP 端口检测',
      description: '目标地址与端口的连通性',
      iconKey: 'port',
      group: FeatureGroup.network,
      route: RoutePath.tcpTool,
      sortOrder: 30,
      requiresNetwork: true,
      keywords: <String>['tcp', '端口', '连通'],
    ),
    FeatureDescriptor(
      moduleId: httpProbe,
      name: 'HTTP 状态检测',
      description: '状态码、响应时间与响应头',
      iconKey: 'http',
      group: FeatureGroup.network,
      route: RoutePath.httpTool,
      sortOrder: 40,
      requiresNetwork: true,
      keywords: <String>['http', '状态码', '接口'],
    ),
    FeatureDescriptor(
      moduleId: subnetCalc,
      name: 'IP 子网计算',
      description: 'IPv4 / CIDR 网段与可用地址',
      iconKey: 'subnet',
      group: FeatureGroup.network,
      route: RoutePath.subnetTool,
      sortOrder: 50,
      keywords: <String>['ip', 'cidr', '子网掩码'],
    ),

    // ---------------------------------------------------- 开发工具
    FeatureDescriptor(
      moduleId: jsonTool,
      name: 'JSON 格式化',
      description: '格式化、压缩与合法性校验',
      iconKey: 'json',
      group: FeatureGroup.development,
      route: RoutePath.jsonTool,
      sortOrder: 10,
      keywords: <String>['json', '格式化', '压缩'],
    ),
    FeatureDescriptor(
      moduleId: base64Tool,
      name: 'Base64 编解码',
      description: '标准 Base64 与 Base64URL',
      iconKey: 'base64',
      group: FeatureGroup.development,
      route: RoutePath.base64Tool,
      sortOrder: 20,
      keywords: <String>['base64', '编码', '解码'],
    ),
    FeatureDescriptor(
      moduleId: urlTool,
      name: 'URL 编解码',
      description: '整段 URL 与组件模式',
      iconKey: 'url',
      group: FeatureGroup.development,
      route: RoutePath.urlTool,
      sortOrder: 30,
      keywords: <String>['url', '编码', '转义'],
    ),
    FeatureDescriptor(
      moduleId: uuidTool,
      name: 'UUID 生成',
      description: 'UUID v4，支持批量',
      iconKey: 'uuid',
      group: FeatureGroup.development,
      route: RoutePath.uuidTool,
      sortOrder: 40,
      keywords: <String>['uuid', '唯一标识'],
    ),
    FeatureDescriptor(
      moduleId: timestampTool,
      name: '时间戳转换',
      description: '秒级/毫秒级与本地、UTC 互转',
      iconKey: 'timestamp',
      group: FeatureGroup.development,
      route: RoutePath.timestampTool,
      sortOrder: 50,
      keywords: <String>['时间戳', 'unix', '时区'],
    ),
    FeatureDescriptor(
      moduleId: cronTool,
      name: 'Cron 解析',
      description: '五字段表达式与下次执行时间',
      iconKey: 'cron',
      group: FeatureGroup.development,
      route: RoutePath.cronTool,
      sortOrder: 60,
      keywords: <String>['cron', '定时', '表达式'],
    ),
    FeatureDescriptor(
      moduleId: jwtTool,
      name: 'JWT 解析',
      description: '解析 Header 与 Payload',
      iconKey: 'jwt',
      group: FeatureGroup.development,
      route: RoutePath.jwtTool,
      sortOrder: 70,
      isSensitive: true,
      keywords: <String>['jwt', 'token', '解析'],
    ),
    FeatureDescriptor(
      moduleId: regexTool,
      name: '正则测试',
      description: '匹配、捕获组与位置',
      iconKey: 'regex',
      group: FeatureGroup.development,
      route: RoutePath.regexTool,
      sortOrder: 80,
      keywords: <String>['正则', 'regex', '匹配'],
    ),
  ];

  static final Map<String, FeatureDescriptor> _byId =
      <String, FeatureDescriptor>{for (final item in all) item.moduleId: item};

  static FeatureDescriptor? find(String moduleId) => _byId[moduleId];

  static List<FeatureDescriptor> byGroup(FeatureGroup group) =>
      all
          .where((item) => item.group == group && item.isEnabled)
          .toList(growable: false)
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// 核心入口：不允许被隐藏。
  static bool isCore(String moduleId) => _byId[moduleId]?.isCore ?? false;

  /// 模块是否敏感（不允许展示验证码、不采集 AI 上下文）。
  static bool isSensitive(String moduleId) =>
      _byId[moduleId]?.isSensitive ?? false;

  /// 按名称、描述与关键词搜索模块。
  static List<FeatureDescriptor> search(String keyword) {
    final query = keyword.trim().toLowerCase();
    if (query.isEmpty) return all;
    return all
        .where((item) {
          if (!item.isEnabled) return false;
          if (item.name.toLowerCase().contains(query)) return true;
          if (item.description.toLowerCase().contains(query)) return true;
          return item.keywords.any(
            (word) => word.toLowerCase().contains(query),
          );
        })
        .toList(growable: false);
  }
}
