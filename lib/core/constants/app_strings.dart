/// 界面文案集中管理。
///
/// V1.0 仅提供简体中文，但所有可见文案集中在此，
/// 后续接入 `flutter_localizations` + ARB 时可整体迁移。
class AppStrings {
  AppStrings._();

  static const String appName = '工具匣';
  static const String appEnglishName = 'ToolBox';
  static const String appSlogan = '工作有序，生活有方。';
  static const String appDescription =
      '工具匣是一款本地优先的个人智能工具集合，集待办管理、知识库、IT 资产、'
      '安全验证、开发运维及实用工具于一体。';

  // 通用
  static const String ok = '确定';
  static const String cancel = '取消';
  static const String save = '保存';
  static const String delete = '删除';
  static const String edit = '编辑';
  static const String retry = '重试';
  static const String reset = '重置';
  static const String close = '关闭';
  static const String done = '完成';
  static const String more = '更多';
  static const String detail = '查看详情';
  static const String loadFailed = '加载失败，请稍后重试';
  static const String operationFailed = '操作失败，请稍后重试';

  // 底部导航（V3.3.0：待办 / 工作 / 知识库）
  static const String tabWorkspace = '工作';
  static const String tabTodo = '待办';
  static const String tabKnowledge = '知识库';

  /// 兼容历史引用。
  static const String tabPending = '待办';
  static const String tabAll = '全部任务';
  static const String tabAssistant = 'AI 助手';

  // 待处理列表
  static const String pendingTitle = '待处理任务';
  static const String todayPending = '今日待处理';
  static const String overdue = '已逾期';
  static const String todayCompleted = '今日已完成';
  static const String pendingEmptyTitle = '暂无待处理任务';
  static const String pendingEmptyMessage = '点击右下角按钮，创建第一条运维任务';
  static const String addTask = '新建任务';
  static const String taskCompleted = '已标记为完成';
  static const String pullToRefresh = '下拉刷新';

  // 全部任务
  static const String allTasksTitle = '全部任务';
  static const String searchHint = '搜索任务标题或描述';
  static const String filterStatus = '状态';
  static const String filterDate = '日期范围';
  static const String filterRepeat = '重复类型';
  static const String filterSort = '排序方式';
  static const String allTasksEmpty = '没有符合条件的任务';
  static const String allTasksEmptyHint = '调整筛选条件，或新建一条任务';
  static const String noMoreData = '没有更多了';
  static const String loadMoreFailed = '加载更多失败，下拉刷新试试';

  // 任务编辑
  static const String createTaskTitle = '新建任务';
  static const String editTaskTitle = '编辑任务';
  static const String taskTitleLabel = '任务标题';
  static const String taskTitleHint = '例如：检查生产服务器磁盘使用率';
  static const String taskDescriptionLabel = '任务描述';
  static const String taskDescriptionHint = '补充操作步骤、影响范围等（可选）';
  static const String reminderTimeLabel = '提醒时间';
  static const String repeatLabel = '重复';
  static const String repeatNone = '不重复';
  static const String repeatWeekly = '每周';
  static const String repeatMonthly = '每月';
  static const String weekdayLabel = '星期几';
  static const String monthDayLabel = '每月日期';
  static const String saveTask = '创建任务';
  static const String saveTaskChanges = '保存修改';
  static const String createSuccess = '任务已创建';
  static const String updateSuccess = '任务已更新';
  static const String deleteSuccess = '任务已删除';
  static const String monthlyHint = '当月不存在该日期时，将在当月最后一天提醒';
  static const String reminderMustBeFuture = '提醒时间必须晚于当前时间';

  // 任务详情
  static const String taskDetailTitle = '任务详情';
  static const String planTimeLabel = '计划时间';
  static const String remindTimeLabel = '提醒时间';
  static const String createdAtLabel = '创建时间';
  static const String completedAtLabel = '完成时间';
  static const String statusLabel = '状态';
  static const String snoozeCountLabel = '延迟次数';
  static const String actionHistory = '操作记录';
  static const String noActionHistory = '暂无操作记录';
  static const String stopRepeat = '停止重复提醒';
  static const String stopRepeatConfirm = '停止后将不再生成后续周期任务，已存在的待处理任务仍可继续处理。';
  static const String repeatStopped = '已停止重复提醒';
  static const String taskDeleted = '任务已删除';
  static const String cancelTask = '取消本次任务';
  static const String cancelled = '已取消本次任务';

  // 延迟提醒
  static const String snoozeTitle = '稍后提醒';
  static const String snoozeDescription = '延迟只影响本次提醒，不改变任务的重复规则';
  static const String snoozedMessage = '已设置稍后提醒';

  // 通知
  static const String notificationDenied = '通知权限未开启，提醒可能无法送达';
  static const String notificationDeniedAction = '去开启';
  static const String exactAlarmDenied = '未开启精确闹钟权限，提醒时间可能延后';
  static const String notificationPermission = '通知权限';
  static const String notificationGranted = '已开启';
  static const String notificationNotGranted = '未开启';
  static const String notificationSettings = '通知与权限';

  // 设置
  static const String settings = '设置';
  static const String appearance = '外观';
  static const String themeMode = '主题模式';
  static const String themeSystem = '跟随系统';
  static const String themeLight = '浅色';
  static const String themeDark = '深色';
  static const String aiService = 'AI 服务';
  static const String about = '关于';
  static const String version = '版本';
  static const String dataStats = '数据统计';
  static const String totalTasks = '历史记录总数';
  static const String activeTasks = '活跃任务数';

  // AI 助手
  static const String assistantTitle = 'AI 助手';
  static const String assistantWelcomeTitle = '让 AI 帮你梳理运维工作';
  static const String assistantWelcomeMessage =
      '可以问我：今天有哪些任务、本周安排、逾期情况，或让我帮你规划处理顺序。';
  static const String assistantInputHint = '输入问题，例如：今天有哪些运维任务？';
  static const String assistantNotConfigured = '尚未配置 AI 服务';
  static const String assistantNotConfiguredMessage =
      '配置 OpenAI 兼容接口的地址、密钥与模型后即可开始对话。';
  static const String configureNow = '去配置';
  static const String newChat = '新对话';
  static const String chatHistory = '历史对话';
  static const String noHistory = '暂无历史对话';
  static const String stopGenerating = '停止生成';
  static const String regenerate = '重新生成';
  static const String copyMessage = '复制';
  static const String copied = '已复制到剪贴板';
  static const String generating = '正在生成…';
  static const String queryingTasks = '正在查询本地任务…';
  static const String privacyTitle = '使用前请了解';
  static const String privacyAgree = '我已知晓';

  // AI 配置
  static const String aiSettingsTitle = 'AI 服务配置';
  static const String serviceName = '服务名称';
  static const String baseUrl = 'Base URL';
  static const String apiKey = 'API Key';
  static const String model = '模型';
  static const String temperature = 'Temperature';
  static const String maxTokens = '最大输出 Token';
  static const String timeout = '请求超时（秒）';
  static const String enableStream = '启用流式输出';
  static const String enableTools = '启用工具调用（Tool Calling）';
  static const String enableToolsHint = '关闭后将使用本地任务摘要注入的降级方案';
  static const String testConnection = '测试连接';
  static const String testSuccess = '连接成功';
  static const String fetchModels = '获取模型列表';
  static const String saveConfig = '保存配置';
  static const String configSaved = 'AI 配置已保存';
  static const String selectModel = '选择模型';
  static const String apiKeyHint = '密钥仅保存在系统安全存储中';
  static const String apiKeyMissing = '请填写 API Key';

  // IT 资产与 OCR 识别（V3）
  static const String assetsTitle = 'IT 资产';
  static const String assetListSubtitle = '资产清单与到期时间';
  static const String assetScanTitle = '智能资产录入';
  static const String assetReviewTitle = '确认识别结果';
  static const String assetDetailTitle = '资产详情';
  static const String assetEmptyTitle = '还没有资产记录';
  static const String assetEmptyMessage = '拍摄云控制台、证书或续费截图，自动识别资产与到期时间';
  static const String assetSearchHint = '搜索名称、实例 ID、IP';
  static const String assetTakePhoto = '拍照识别';
  static const String assetPickGallery = '从相册选择';
  static const String assetRecognizing = '正在本机识别文字…';
  static const String assetAnalyzing = '正在分析识别内容…';
  static const String assetPrivacyNotice =
      '图片仅在本机完成文字识别，不会上传。点击「发送并分析」后，下方文本才会发送给你配置的 AI 服务。';
  static const String assetOcrEditableHint = '可在此删除不希望发送的敏感内容';
  static const String assetSendToAi = '发送并分析';
  static const String assetReScan = '重新识别';
  static const String assetCrop = '裁剪区域';
  static const String assetReselect = '重新选择';
  static const String assetImportAction = '导入所选资产';
  static const String assetImportDone = '导入完成';
  static const String assetCreateRenewalTask = '为有到期时间的资产创建续费提醒';
  static const String assetAllowDuplicate = '允许创建疑似重复的资产';
  static const String assetNoExpiry = '未设置到期时间';
  static const String assetLinkedTasks = '关联的运维任务';
  static const String assetNoLinkedTasks = '暂无关联任务';
  static const String assetCreateRenewal = '生成续费提醒';
  static const String assetEditInfo = '编辑资产信息';
  static const String assetArchive = '归档资产';
  static const String assetArchived = '资产已归档';
  static const String assetAiNotConfigured = '尚未配置 AI 服务，无法进行结构化分析';
  static const String assetOcrEmpty = '未识别到文字，请确认截图清晰后重试';

  // 工作页与更多工具（V3.3.0）
  static const String workspaceTitle = '工作';
  static const String myTools = '我的工具';
  static const String myToolsEmptyTitle = '还没有添加任何工具';
  static const String myToolsEmptyMessage = '点击下方「更多工具」，把常用的功能添加到这里';
  static const String moreTools = '更多工具';
  static const String moreToolsTitle = '更多工具';
  static const String toolsSearchHint = '搜索工具名称、描述或关键词';
  static const String toolAdded = '已添加';
  static const String toolAdd = '添加';
  static const String toolRemove = '移除';
  static const String toolAddedTip = '已添加到工作页';
  static const String toolRemovedTip = '已从工作页移除，数据不会受影响';
  static const String toolsManageMode = '编辑工具';
  static const String toolsManageDone = '完成';
  static const String toolsManageHint = '拖动可调整顺序，点击右上角「−」移除快捷入口';
  static const String resetToolLayout = '恢复默认布局';
  static const String resetToolLayoutConfirm = '将清除自定义排序并恢复默认工具入口，工具数据本身不受影响。';
  static const String shortcutsTooManyTip = '工具入口较多，可以移除不常用入口让首页更紧凑。';
  static const String recordNotFound = '该记录不存在或已被删除。';
  static const String backToPrevious = '返回';

  // 知识库首页（V3.3.0）
  static const String knowledgeTitle = '知识库';
  static const String knowledgeSearchEntry = '搜索知识…';
  static const String commonCategories = '常用分类';
  static const String moreCategories = '更多分类';
  static const String moreCategoriesTitle = '全部分类';
  static const String knowledgeCategorySearchHint = '搜索分类名称';
  static const String knowledgeCategoryAdded = '已添加到首页';
  static const String knowledgeCategoryRemoved = '已从首页移除，分类与文档不受影响';
  static const String knowledgeDrafts = '草稿';
  static const String knowledgeRecentEdited = '最近编辑';
  static const String knowledgeViewAll = '查看全部';
  static const String categoryDocCount = '篇文档';
  static const String categoryChildCount = '个子分类';
  static const String knowledgeNoCommonCategory = '还没有常用分类';
  static const String knowledgeNoCommonCategoryMessage =
      '点击「更多分类」，把常用的知识分类添加到首页';
}
