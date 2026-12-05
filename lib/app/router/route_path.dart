/// 路由路径常量。
///
/// 路由采用 go_router 手写配置，路径集中在此处管理，避免散落字符串。
class RoutePath {
  RoutePath._();

  // ------------------------------------------------------------ 底部 Tab

  /// Tab 1：工作（用户添加的常用工具）。
  static const String workspace = '/workspace';

  /// Tab 2：当前待办（默认启动）。
  static const String pending = '/pending';

  /// Tab 3：知识库。
  static const String knowledge = '/knowledge';

  /// 更多工具（工作页「更多工具」入口）。
  static const String moreTools = '/workspace/tools';

  // ------------------------------------------------------------ 任务

  /// 全部任务（由工作页或待办页更多菜单进入）。
  static const String allTasks = '/all';

  /// 新建任务。
  static const String taskNew = '/task/new';

  /// 运维日历。
  static const String calendar = '/calendar';

  /// 任务详情（参数为执行记录 ID）。
  static String taskDetailOf(String instanceId) => '/task/$instanceId';

  /// 编辑任务（参数为任务定义 ID）。
  static String taskEditOf(String taskId) => '/task/$taskId/edit';

  // ------------------------------------------------------------ AI 助手

  /// AI 全屏聊天页。
  static const String assistant = '/assistant';

  /// AI 服务配置。
  static const String aiSettings = '/settings/ai';

  // ------------------------------------------------------------ 资产

  /// IT 资产列表。
  static const String assets = '/assets';

  /// 资产识别（拍照 / 相册）。
  static const String assetImport = '/assets/import';

  /// 资产识别结果预览。
  static const String assetReview = '/assets/review';

  /// 资产详情（参数为资产 ID）。
  static String assetDetailOf(String id) => '/assets/$id';

  // ------------------------------------------------------------ 知识库

  /// 新建知识文档。
  static const String knowledgeNew = '/knowledge/new';

  /// 知识库搜索页。
  static const String knowledgeSearch = '/knowledge/search';

  /// 知识文档列表（支持分类、范围与关键词参数）。
  static const String knowledgeList = '/knowledge/list';

  /// 知识分类管理。
  static const String knowledgeCategories = '/knowledge/categories';

  /// 知识文档详情。
  static String knowledgeDocOf(String id) => '/knowledge/doc/$id';

  /// 编辑知识文档。
  static String knowledgeEditOf(String id) => '/knowledge/doc/$id/edit';

  /// 知识历史版本。
  static String knowledgeVersionsOf(String id) => '/knowledge/doc/$id/versions';

  /// 知识草稿列表。
  static const String knowledgeDrafts = '/knowledge/drafts';

  /// 全部分类浏览（首页「更多分类」入口）。
  static const String knowledgeCategoriesBrowse =
      '/knowledge/categories/browse';

  /// 知识分类详情（参数为分类 ID）。
  static String knowledgeCategoryOf(String id) => '/knowledge/category/$id';

  // ------------------------------------------------------------ MFA

  /// 虚拟 MFA 身份验证器首页。
  static const String mfa = '/mfa';

  /// 新增 MFA 账号。
  static const String mfaAdd = '/mfa/add';

  /// MFA 账号编辑。
  static String mfaAccountOf(String id) => '/mfa/account/$id';

  /// MFA 分类管理。
  static const String mfaCategories = '/mfa/categories';

  /// MFA 加密备份与恢复。
  static const String mfaBackup = '/mfa/backup';

  // ------------------------------------------------------------ 安全工具

  static const String passwordGenerator = '/tools/password';

  static const String hashTool = '/tools/hash';

  static const String qrTool = '/tools/qr';

  // ------------------------------------------------------------ 网络工具

  static const String sslTool = '/tools/ssl';

  static const String dnsTool = '/tools/dns';

  static const String tcpTool = '/tools/tcp';

  static const String httpTool = '/tools/http';

  static const String subnetTool = '/tools/subnet';

  // ------------------------------------------------------------ 开发工具

  static const String jsonTool = '/tools/json';

  static const String base64Tool = '/tools/base64';

  static const String urlTool = '/tools/url';

  static const String uuidTool = '/tools/uuid';

  static const String timestampTool = '/tools/timestamp';

  static const String cronTool = '/tools/cron';

  static const String jwtTool = '/tools/jwt';

  static const String regexTool = '/tools/regex';

  // ------------------------------------------------------------ 设置

  /// 设置。
  static const String settings = '/settings';

  /// 提醒健康检查。
  static const String notificationHealth = '/settings/notifications';

  /// 任务分类管理。
  static const String categories = '/settings/categories';

  /// 新增任务分类。
  static const String categoryNew = '/settings/categories/new';

  /// 编辑任务分类（参数为分类 ID）。
  static String categoryEditOf(String id) => '/settings/categories/$id';

  /// 数据备份与恢复。
  static const String backup = '/settings/backup';

  /// 安全与隐私设置。
  static const String securitySettings = '/settings/security';

  /// 已在路由器中注册的静态路径。
  ///
  /// 用于校验 FeatureRegistry 中的模块路由是否真实可达：
  /// 注册表新增模块时，如果这里没有对应路径，回归测试会失败，
  /// 避免出现「注册了工具但没有页面」的空入口。
  static const List<String> registered = <String>[
    workspace,
    pending,
    knowledge,
    moreTools,
    allTasks,
    taskNew,
    calendar,
    assistant,
    aiSettings,
    assets,
    assetImport,
    assetReview,
    knowledgeNew,
    knowledgeSearch,
    knowledgeList,
    knowledgeCategories,
    knowledgeCategoriesBrowse,
    knowledgeDrafts,
    mfa,
    mfaAdd,
    mfaCategories,
    mfaBackup,
    passwordGenerator,
    hashTool,
    qrTool,
    sslTool,
    dnsTool,
    tcpTool,
    httpTool,
    subnetTool,
    jsonTool,
    base64Tool,
    urlTool,
    uuidTool,
    timestampTool,
    cronTool,
    jwtTool,
    regexTool,
    settings,
    notificationHealth,
    categories,
    categoryNew,
    backup,
  ];
}
