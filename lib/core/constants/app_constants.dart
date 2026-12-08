/// 应用级常量集中管理，避免魔法数字散落在业务代码中。
class AppConstants {
  const AppConstants._();

  /// 中文名称（用户可见）。
  static const String appName = '工具匣';

  /// 英文名称（用户可见）。
  static const String appEnglishName = 'ToolBox';

  /// 品牌标语。
  static const String appSlogan = '工作有序，生活有方。';

  /// 应用简介。
  static const String appDescription =
      '工具匣是一款本地优先的个人智能工具集合，集待办管理、知识库、IT 资产、'
      '安全验证、开发运维及实用工具于一体。';

  static const String appVersion = '3.3.3';

  /// 本地数据库文件名。
  ///
  /// 品牌更名不改变数据库文件名，避免系统将应用识别为全新安装而丢失历史数据。
  static const String databaseName = 'zodiac_ops.db';

  /// 数据库版本号。新增迁移脚本时必须同步递增。
  static const int databaseVersion = 7;

  /// 列表分页大小。
  static const int pageSize = 20;

  /// 周期任务向前滚动创建执行记录的时间窗口（天）。
  static const int instanceHorizonDays = 30;

  /// 单次滚动最多创建的执行记录数，防止异常规则造成死循环。
  static const int maxInstancesPerRoll = 8;

  /// 同时注册的系统通知上限。
  ///
  /// iOS 单应用待调度通知上限为 64，这里保留 4 条余量用于测试通知与逾期补提醒；
  /// Android 无硬性上限，同样沿用该窗口，避免一次注册过多闹钟。
  static const int maxScheduledNotifications = 60;

  /// 逾期汇总补提醒的固定通知 ID，避免重复弹出多条。
  static const int overdueSummaryNotificationId = 900001;

  /// 测试通知的固定通知 ID。
  static const int testNotificationId = 900002;

  /// AI 单轮对话中工具调用的最大轮数，避免模型无限循环。
  static const int maxToolRounds = 4;

  /// 任务描述的最大长度。
  static const int maxDescriptionLength = 2000;

  /// 任务标题的最大长度。
  static const int maxTitleLength = 100;

  /// AI 操作计划有效期（分钟）。
  static const int aiOperationTtlMinutes = 30;

  /// 单次批量操作允许处理的最大任务数。
  static const int maxBatchOperations = 20;

  /// 待处理列表单页容量。
  static const int pendingPageSize = 50;

  /// 单次 OCR 识别允许导入的资产上限，避免个别截图触发超大批量写入。
  static const int maxAssetsPerImport = 100;

  /// 资产到期续费提醒的默认提前天数。
  static const int defaultAssetAdvanceDays = 7;

  /// 发送给 AI 的 OCR 文本上限（字符），超出部分截断并提示用户。
  static const int maxOcrTextForAi = 12000;

  /// 资产列表单页容量。
  static const int assetPageSize = 30;

  /// 全局统一的动画时长。
  static const Duration animationDuration = Duration(milliseconds: 200);

  // ------------------------------------------------------------ V3.2.0

  /// 应用版本名称，用于「关于」与备份文件头。
  static const String appVersionName = 'V3.3.3 验证器解锁与后台锁定修复';

  /// 知识分类最大层级（UI 与业务层共同限制）。
  static const int maxKnowledgeCategoryDepth = 5;

  /// 知识库分页大小。
  static const int knowledgePageSize = 20;

  /// 知识文档标题最大长度。
  static const int maxKnowledgeTitleLength = 120;

  /// 知识文档摘要最大长度。
  static const int maxKnowledgeSummaryLength = 500;

  /// 知识文档正文最大长度（字符）。
  static const int maxKnowledgeContentLength = 200000;

  /// 知识标签数量上限。
  static const int maxKnowledgeTags = 20;

  /// 知识附件单文件默认上限（20MB）。
  static const int maxKnowledgeAttachmentBytes = 20 * 1024 * 1024;

  /// 知识历史版本默认保留数量。
  static const int defaultKnowledgeVersionRetention = 20;

  /// 知识草稿自动保存间隔（秒）。
  static const int knowledgeAutoSaveSeconds = 5;

  /// 工作页常用工具数量提示阈值（软提示，不限制添加）。
  ///
  /// V3.3.0 起工作页改用「我的工具」宫格，长度只取决于用户主动添加的数量，
  /// 因此不再设置硬性上限，仅在超过该数量时提示可以移除不常用入口。
  static const int workspaceShortcutHintThreshold = 12;

  /// 工作页每行展示的工具入口数量（按屏宽自适应）。
  static const int workspaceGridColumns = 4;

  /// 工作页最近使用工具数量。
  static const int maxRecentTools = 4;

  /// 知识库首页最近编辑文档数量默认值。
  static const int knowledgeHomeRecentLimit = 5;

  /// MFA 默认验证码周期（秒）。
  static const int mfaDefaultPeriodSeconds = 30;

  /// MFA 允许的周期范围（秒）。
  static const int mfaMinPeriodSeconds = 10;
  static const int mfaMaxPeriodSeconds = 600;

  /// MFA 首次进入生效的默认锁定配置。
  static const int mfaDefaultIdleLockSeconds = 60;

  /// 复制 MFA 验证码后自动清理剪贴板的默认秒数。
  static const int mfaDefaultClipboardClearSeconds = 30;

  /// MFA 独立备份文件格式版本。
  static const int mfaBackupFormatVersion = 1;

  /// 普通业务备份文件格式版本。
  static const int businessBackupFormatVersion = 1;

  /// 备份文件大小上限（100MB），防止恶意文件耗尽内存。
  static const int maxBackupFileBytes = 100 * 1024 * 1024;

  /// 历史备份使用的密码派生迭代次数（PBKDF2-HMAC-SHA256）。
  ///
  /// 仅作为「旧备份缺少 kdf 参数」时的兜底值，不再用于新加密。
  static const int backupKdfIterations = 120000;

  /// 新建备份使用的密码派生迭代次数（V3.3.1 提升）。
  ///
  /// 实测（x86_64 JIT，PBKDF2-HMAC-SHA256 / 32 字节密钥）：
  /// 120000 ≈ 280ms、310000 ≈ 640ms、600000 ≈ 1240ms。
  /// 移动端 AOT 约为该值的 2~4 倍，仅用于一次性的手动备份/恢复，
  /// 属于可接受的等待，同时显著提高离线爆破成本。
  static const int backupKdfIterationsCurrent = 600000;

  /// 导入时可接受的最小迭代次数，低于此值视为弱参数并拒绝。
  ///
  /// 必须 ≤ 历史值 120000，否则旧备份将无法恢复。
  static const int backupKdfMinIterations = 10000;

  /// 备份密码派生迭代次数上限，导入时拒绝超限参数（防 DoS）。
  static const int backupKdfMaxIterations = 600000;

  /// SSL 检测默认端口。
  static const int sslDefaultPort = 443;

  /// SSL 证书默认提前提醒天数。
  static const int sslDefaultReminderDays = 7;

  /// SSL 检测默认连接超时（秒）。
  static const int sslDefaultTimeoutSeconds = 10;

  /// 网络诊断历史默认保留天数。
  static const int networkHistoryRetentionDays = 30;

  /// 正则测试输入文本上限（字符），避免复杂表达式阻塞 UI。
  static const int maxRegexTextLength = 20000;

  /// JSON 工具输入上限（字符）。
  static const int maxJsonToolLength = 500000;

  /// HTTP 检测响应体最大读取字节数。
  static const int maxHttpProbeBodyBytes = 32 * 1024;

  /// 批量生成密码 / UUID 的数量上限。
  static const int maxBatchGenerateCount = 50;

  /// 单个文件哈希流式读取的分块大小。
  static const int hashChunkBytes = 64 * 1024;
}
