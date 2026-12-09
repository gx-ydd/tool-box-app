// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => '工具匣';

  @override
  String get appSlogan => '工作有序，生活有方。';

  @override
  String get appDescription =>
      '工具匣是一款本地优先的个人智能工具集合，集待办管理、知识库、IT 资产、安全验证、开发运维及实用工具于一体。';

  @override
  String get appVersionName => 'V3.4.1 安全加固与国际化补全';

  @override
  String get commonOk => '确定';

  @override
  String get commonCancel => '取消';

  @override
  String get commonSave => '保存';

  @override
  String get commonDelete => '删除';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonRetry => '重试';

  @override
  String get commonReset => '重置';

  @override
  String get commonClose => '关闭';

  @override
  String get commonDone => '完成';

  @override
  String get commonMore => '更多';

  @override
  String get commonDetail => '查看详情';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonCopy => '复制';

  @override
  String get commonCopied => '已复制到剪贴板';

  @override
  String get commonSearch => '搜索';

  @override
  String get commonBack => '返回';

  @override
  String get commonAdd => '添加';

  @override
  String get commonRemove => '移除';

  @override
  String get commonLoading => '正在加载…';

  @override
  String get commonLoadFailed => '加载失败，请稍后重试';

  @override
  String get commonOperationFailed => '操作失败，请稍后重试';

  @override
  String get commonRetryLater => '请稍后重试';

  @override
  String get commonNoMoreData => '没有更多了';

  @override
  String get commonLoadMoreFailed => '加载更多失败，下拉刷新试试';

  @override
  String get commonPullToRefresh => '下拉刷新';

  @override
  String get commonProcessing => '正在处理…';

  @override
  String get commonUnknown => '未知';

  @override
  String get commonNotSet => '未设置';

  @override
  String get commonNone => '无';

  @override
  String get commonEnabled => '已开启';

  @override
  String get commonDisabled => '已关闭';

  @override
  String get commonGranted => '已开启';

  @override
  String get commonNotGranted => '未开启';

  @override
  String get commonApply => '申请';

  @override
  String get commonGoToSettings => '去设置';

  @override
  String commonRecords(int count) {
    return '共 $count 条记录';
  }

  @override
  String commonItems(int count) {
    return '共 $count 项';
  }

  @override
  String commonDays(int count) {
    return '$count 天';
  }

  @override
  String commonItemCount(int count) {
    return '共 $count 项';
  }

  @override
  String get navTasks => '待办';

  @override
  String get navWorkspace => '工作';

  @override
  String get navKnowledge => '知识库';

  @override
  String get tabAllTasks => '全部任务';

  @override
  String get tabAssistant => 'AI 助手';

  @override
  String get errorNetworkTimeout => '网络请求超时';

  @override
  String get errorPermissionDenied => '权限未授权';

  @override
  String get errorDataNotFound => '记录不存在';

  @override
  String get errorInvalidInput => '输入内容无效';

  @override
  String get errorBackupFailed => '备份失败';

  @override
  String get errorRestoreFailed => '恢复失败';

  @override
  String get errorAuthenticationFailed => '身份验证失败';

  @override
  String get errorUnknown => '出了点问题';

  @override
  String get errorBootstrapFailed => '应用初始化失败';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsThemeMode => '主题模式';

  @override
  String get settingsThemeSystem => '跟随系统';

  @override
  String get settingsThemeLight => '浅色';

  @override
  String get settingsThemeDark => '深色';

  @override
  String get settingsNotifications => '通知与权限';

  @override
  String get settingsNotificationPermission => '通知权限';

  @override
  String get settingsNotificationChecking => '正在检查…';

  @override
  String get settingsNotificationUnsupported => '当前平台不支持本地通知';

  @override
  String get settingsNotificationGrantedTip => '通知权限已开启';

  @override
  String get settingsNotificationDeniedTip => '未获得通知权限，请到系统设置中手动开启';

  @override
  String get settingsNotificationHealth => '提醒健康检查';

  @override
  String get settingsNotificationHealthSubtitle => '权限、精确闹钟、调度数量与异常记录';

  @override
  String get settingsExactAlarm => '精确闹钟';

  @override
  String get settingsExactAlarmAllowed => '已允许精确提醒';

  @override
  String get settingsExactAlarmDenied => '未开启精确闹钟权限，提醒时间可能延后';

  @override
  String get settingsTaskCategories => '任务分类';

  @override
  String get settingsTaskCategoriesSubtitle => '维护分类、图标与默认提醒策略';

  @override
  String get settingsAssets => 'IT 资产';

  @override
  String get settingsAssetsSubtitle => '拍照识别资产、管理到期时间与续费提醒';

  @override
  String get settingsAiService => 'AI 服务';

  @override
  String get settingsSecurityBackup => '安全与备份';

  @override
  String get settingsMfa => '虚拟 MFA 身份验证器';

  @override
  String get settingsMfaSubtitle => '标准 TOTP 验证码，密钥保存在系统安全存储';

  @override
  String get settingsMfaBackup => '验证器加密备份';

  @override
  String get settingsMfaBackupSubtitle => '独立加密文件，不包含在普通备份中';

  @override
  String get settingsDataBackup => '数据备份与恢复';

  @override
  String get settingsDataBackupSubtitle => '任务、资产、知识库、聊天记录与工具偏好';

  @override
  String get settingsWorkspaceKnowledge => '工作台与知识库';

  @override
  String get settingsWorkspaceOverview => '显示运维概览';

  @override
  String get settingsWorkspaceOverviewSubtitle => '今日待办、逾期与资产到期统计';

  @override
  String get settingsWorkspaceFavorites => '显示常用功能';

  @override
  String get settingsWorkspaceRecent => '显示最近使用';

  @override
  String get settingsAiFloating => '启用全局 AI 悬浮入口';

  @override
  String get settingsAiFloatingSubtitle => '敏感页面会自动隐藏入口';

  @override
  String get settingsKnowledgeVersionRetention => '知识版本保留数量';

  @override
  String settingsKnowledgeVersionRetentionSubtitle(int count) {
    return '保留最近 $count 个正式版本';
  }

  @override
  String get settingsKnowledgeFullTextSearch => '知识全文检索';

  @override
  String get settingsDataStats => '数据统计';

  @override
  String get settingsStatTotalTasks => '历史记录总数';

  @override
  String get settingsStatActiveTasks => '活跃任务数';

  @override
  String get settingsStatPendingToday => '今日待处理';

  @override
  String get settingsStorage => '存储空间';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsAppIntro => '应用简介';

  @override
  String get settingsVersion => '版本';

  @override
  String get settingsDataStorage => '数据存储';

  @override
  String get settingsDataStorageSubtitle =>
      '任务与聊天记录保存在本机 SQLite，API Key 保存在系统安全存储';

  @override
  String get settingsLanguage => '语言';

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get settingsLanguageSubtitle => '应用的界面语言';

  @override
  String get settingsLanguageChanged => '语言已更新';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChineseSimplified => '简体中文';

  @override
  String get errorBootstrapMessage => '请重启应用后重试；若问题持续出现，请检查设备存储空间。';

  @override
  String get workspaceTitle => '工作';

  @override
  String get workspaceOverviewFailed => '概览加载失败，请稍后重试';

  @override
  String get workspaceToolsFailed => '工具入口加载失败，请稍后重试';

  @override
  String get workspaceMyTools => '我的工具';

  @override
  String get workspaceEditTools => '编辑工具';

  @override
  String get workspaceEditHint => '拖动可调整顺序，点击右上角「−」移除快捷入口';

  @override
  String get workspaceNoToolsTitle => '还没有添加任何工具';

  @override
  String get workspaceNoToolsMessage => '点击下方「更多工具」，把常用的功能添加到这里';

  @override
  String get workspaceMoreTools => '更多工具';

  @override
  String get workspaceRestoreDefault => '恢复默认布局';

  @override
  String get workspaceRestoreDefaultConfirm => '将清除自定义排序并恢复默认工具入口，工具数据本身不受影响。';

  @override
  String get workspaceTooManyHint => '工具入口较多，可以移除不常用入口让首页更紧凑。';

  @override
  String get workspaceToolAddedTip => '已添加到工作页';

  @override
  String get workspaceToolRemovedTip => '已从工作页移除，数据不会受影响';

  @override
  String get workspaceAssets => 'IT 资产';

  @override
  String get workspaceExpiringSoon => '30 天内到期';

  @override
  String get workspaceOverdue => '已逾期';

  @override
  String workspaceAddedCount(int count) {
    return '已添加 $count 个';
  }

  @override
  String get featuresTitle => '功能';

  @override
  String get moreToolsTitle => '更多工具';

  @override
  String get moreToolsSearchHint => '搜索工具名称、描述或关键词';

  @override
  String moreToolsAddedCount(int count) {
    return '已添加 $count 个';
  }

  @override
  String get moreToolsLoading => '正在加载工具…';

  @override
  String get moreToolsEmptyTitle => '暂无可用工具';

  @override
  String get moreToolsEmptyMessage => '请检查应用是否完整安装后重试';

  @override
  String get moreToolsNoMatchTitle => '没有匹配的工具';

  @override
  String get moreToolsNoMatchMessage => '试试「证书」「备份」「JSON」等关键词';

  @override
  String get toolAdd => '添加';

  @override
  String get toolRemove => '移除';

  @override
  String get toolAdded => '已添加';

  @override
  String get featureGroupOperations => '运维管理';

  @override
  String get featureGroupSecurity => '安全工具';

  @override
  String get featureGroupNetwork => '网络工具';

  @override
  String get featureGroupDevelopment => '开发工具';

  @override
  String get featurePendingTasksName => '当前待办';

  @override
  String get featurePendingTasksDesc => '全部未处理的任务';

  @override
  String get featureAllTasksName => '全部任务';

  @override
  String get featureAllTasksDesc => '历史记录、搜索与筛选';

  @override
  String get featureNewTaskName => '新增任务';

  @override
  String get featureNewTaskDesc => '创建一次性或周期任务';

  @override
  String get featureCalendarName => '任务日历';

  @override
  String get featureCalendarDesc => '按月查看每日任务';

  @override
  String get featureAssetListName => 'IT 资产';

  @override
  String get featureAssetListDesc => '资产清单与到期时间';

  @override
  String get featureAssetOcrName => '智能识图';

  @override
  String get featureAssetOcrDesc => '本机识别截图文字并结构化';

  @override
  String get featureAssetImportName => '拍照导入资产';

  @override
  String get featureAssetImportDesc => '拍照识别云资源并批量导入';

  @override
  String get featureTaskCategoriesName => '任务分类管理';

  @override
  String get featureTaskCategoriesDesc => '维护任务分类与默认提醒';

  @override
  String get featureNotificationHealthName => '提醒健康检查';

  @override
  String get featureNotificationHealthDesc => '权限、精确闹钟与调度校准';

  @override
  String get featureBusinessBackupName => '数据备份与恢复';

  @override
  String get featureBusinessBackupDesc => '本地加密备份与合并恢复';

  @override
  String get featureMfaName => '虚拟 MFA';

  @override
  String get featureMfaDesc => '标准 TOTP 动态验证码';

  @override
  String get featurePasswordGeneratorName => '密码生成器';

  @override
  String get featurePasswordGeneratorDesc => '密码学安全随机密码';

  @override
  String get featureHashName => '哈希计算';

  @override
  String get featureHashDesc => 'MD5 / SHA1 / SHA256 / SHA512';

  @override
  String get featureQrName => '二维码工具';

  @override
  String get featureQrDesc => '生成与本机识别二维码';

  @override
  String get featureSslName => 'SSL 证书检测';

  @override
  String get featureSslDesc => '证书到期、域名匹配与信任链';

  @override
  String get featureDnsName => 'DNS 查询';

  @override
  String get featureDnsDesc => 'A / AAAA / CNAME / MX / TXT / NS';

  @override
  String get featureTcpName => 'TCP 端口检测';

  @override
  String get featureTcpDesc => '目标地址与端口的连通性';

  @override
  String get featureHttpName => 'HTTP 状态检测';

  @override
  String get featureHttpDesc => '状态码、响应时间与响应头';

  @override
  String get featureSubnetName => 'IP 子网计算';

  @override
  String get featureSubnetDesc => 'IPv4 / CIDR 网段与可用地址';

  @override
  String get featureJsonName => 'JSON 格式化';

  @override
  String get featureJsonDesc => '格式化、压缩与合法性校验';

  @override
  String get featureBase64Name => 'Base64 编解码';

  @override
  String get featureBase64Desc => '标准 Base64 与 Base64URL';

  @override
  String get featureUrlName => 'URL 编解码';

  @override
  String get featureUrlDesc => '整段 URL 与组件模式';

  @override
  String get featureUuidName => 'UUID 生成';

  @override
  String get featureUuidDesc => 'UUID v4，支持批量';

  @override
  String get featureTimestampName => '时间戳转换';

  @override
  String get featureTimestampDesc => '秒级/毫秒级与本地、UTC 互转';

  @override
  String get featureCronName => 'Cron 解析';

  @override
  String get featureCronDesc => '五字段表达式与下次执行时间';

  @override
  String get featureJwtName => 'JWT 解析';

  @override
  String get featureJwtDesc => '解析 Header 与 Payload';

  @override
  String get featureRegexName => '正则测试';

  @override
  String get featureRegexDesc => '匹配、捕获组与位置';

  @override
  String get categoryManageTitle => '任务分类管理';

  @override
  String get assetListTitle => 'IT 资产';

  @override
  String get aiSettingsTitle => 'AI 服务配置';

  @override
  String get aiNotConfigured => '尚未配置 AI 服务';

  @override
  String get appAboutLine => 'ToolBox · 工作有序，生活有方。';

  @override
  String get taskCategorySslCertificateName => 'SSL 证书更换';

  @override
  String get taskCategorySslCertificateDesc => '证书签发、部署与到期更换';

  @override
  String get taskCategoryServerRenewalName => '服务器续费';

  @override
  String get taskCategoryServerRenewalDesc => '云主机、物理机、带宽续费';

  @override
  String get taskCategoryDomainRenewalName => '域名续费';

  @override
  String get taskCategoryDomainRenewalDesc => '域名注册与到期续费';

  @override
  String get taskCategoryCloudResourceRenewalName => '云服务及资源续费';

  @override
  String get taskCategoryCloudResourceRenewalDesc => '对象存储、数据库、CDN 等资源续费';

  @override
  String get taskCategorySoftwareLicenseRenewalName => '软件授权及许可证续费';

  @override
  String get taskCategorySoftwareLicenseRenewalDesc => '商业软件、订阅服务授权续期';

  @override
  String get taskCategoryServerInspectionName => '服务器巡检';

  @override
  String get taskCategoryServerInspectionDesc => '登录服务器检查运行状态与资源使用';

  @override
  String get taskCategoryDatabaseInspectionName => '数据库巡检';

  @override
  String get taskCategoryDatabaseInspectionDesc => '连接数、慢查询、主从状态检查';

  @override
  String get taskCategoryDataBackupCheckName => '数据备份检查';

  @override
  String get taskCategoryDataBackupCheckDesc => '确认备份任务成功与备份文件可读';

  @override
  String get taskCategoryDataRestoreDrillName => '数据恢复演练';

  @override
  String get taskCategoryDataRestoreDrillDesc => '在隔离环境验证备份可恢复';

  @override
  String get taskCategorySystemPatchName => '系统更新及补丁安装';

  @override
  String get taskCategorySystemPatchDesc => '操作系统与中间件安全补丁';

  @override
  String get taskCategorySecurityScanName => '安全漏洞扫描';

  @override
  String get taskCategorySecurityScanDesc => '主机、应用与依赖漏洞扫描';

  @override
  String get taskCategoryAccountPermissionAuditName => '账号及权限审计';

  @override
  String get taskCategoryAccountPermissionAuditDesc => '账号清单、权限最小化核对';

  @override
  String get taskCategoryCredentialRotationName => '密钥及凭证轮换';

  @override
  String get taskCategoryCredentialRotationDesc => 'API Key、访问密钥、证书私钥轮换';

  @override
  String get taskCategoryLogDiskCleanupName => '日志及磁盘空间清理';

  @override
  String get taskCategoryLogDiskCleanupDesc => '归档日志、清理临时文件与磁盘水位';

  @override
  String get taskCategoryNetworkDeviceInspectionName => '网络及设备巡检';

  @override
  String get taskCategoryNetworkDeviceInspectionDesc => '交换机、防火墙、链路状态检查';

  @override
  String get taskCategoryAppHealthCheckName => '应用服务健康检查';

  @override
  String get taskCategoryAppHealthCheckDesc => '核心接口、依赖服务可用性验证';

  @override
  String get taskCategoryPerformanceCapacityCheckName => '系统性能及容量检查';

  @override
  String get taskCategoryPerformanceCapacityCheckDesc => 'CPU、内存、存储容量趋势分析';

  @override
  String get taskCategoryDisasterRecoveryDrillName => '灾备及应急演练';

  @override
  String get taskCategoryDisasterRecoveryDrillDesc => '切换演练、应急预案有效性验证';

  @override
  String get taskCategoryOtherName => '其他';

  @override
  String get taskCategoryOtherDesc => '未归类的运维任务';

  @override
  String get weekdayMonday => '周一';

  @override
  String get weekdayMondayShort => '一';

  @override
  String get weekdayTuesday => '周二';

  @override
  String get weekdayTuesdayShort => '二';

  @override
  String get weekdayWednesday => '周三';

  @override
  String get weekdayWednesdayShort => '三';

  @override
  String get weekdayThursday => '周四';

  @override
  String get weekdayThursdayShort => '四';

  @override
  String get weekdayFriday => '周五';

  @override
  String get weekdayFridayShort => '五';

  @override
  String get weekdaySaturday => '周六';

  @override
  String get weekdaySaturdayShort => '六';

  @override
  String get weekdaySunday => '周日';

  @override
  String get weekdaySundayShort => '日';

  @override
  String get relativeToday => '今天';

  @override
  String get relativeYesterday => '昨天';

  @override
  String get relativeTomorrow => '明天';

  @override
  String get relativeJustNow => '刚刚';

  @override
  String relativeOverdue(String duration) {
    return '逾期 $duration';
  }

  @override
  String relativeAfter(String duration) {
    return '$duration后';
  }

  @override
  String get durationLessThanMinute => '不到 1 分钟';

  @override
  String durationMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String durationHours(int count) {
    return '$count 小时';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String durationDays(int count) {
    return '$count 天';
  }

  @override
  String durationDaysHours(int days, int hours) {
    return '$days 天 $hours 小时';
  }

  @override
  String get commonRefresh => '刷新';

  @override
  String get commonLoadMore => '加载更多';

  @override
  String get commonExpandAll => '全部展开';

  @override
  String get commonCollapseAll => '全部折叠';

  @override
  String get commonCheck => '检查';

  @override
  String get pendingTasksTitle => '待处理任务';

  @override
  String get pendingLoading => '正在加载任务…';

  @override
  String get pendingEmptyTitle => '暂无待处理任务';

  @override
  String get pendingEmptyMessage => '点击右下角按钮，创建第一条运维任务';

  @override
  String get taskAddTask => '新建任务';

  @override
  String get taskTodayPending => '今日待处理';

  @override
  String get taskOverdue => '已逾期';

  @override
  String get taskAllOpen => '全部待处理';

  @override
  String get taskSchedule => '任务日程';

  @override
  String taskItemCount(int count) {
    return '$count 项任务';
  }

  @override
  String taskOverdueCount(int count) {
    return '逾期 $count';
  }

  @override
  String get notificationDenied => '通知权限未开启，提醒可能无法送达';

  @override
  String get notificationDeniedAction => '去开启';

  @override
  String get notificationExactAction => '去开启精确';

  @override
  String get taskMarkComplete => '标记完成';

  @override
  String get taskCompleteAndGenerate => '完成并生成下次待办';

  @override
  String get taskGenerateNext => '生成下次待办';

  @override
  String taskExpiresAt(String date) {
    return '到期 $date';
  }

  @override
  String taskCompletedAt(String date) {
    return '完成于 $date';
  }

  @override
  String get taskHandleTitle => '处理运维任务';

  @override
  String get taskOnlyComplete => '仅标记完成';

  @override
  String get taskOnlyCompleteSubtitle => '本次任务结束，不生成新的待办';

  @override
  String get taskCompleteAndGenerateSubtitle => '按分类策略自动安排下一次提醒';

  @override
  String taskGeneratedNext(String time) {
    return '已生成下次待办，将于 $time 提醒。';
  }

  @override
  String get taskCancelMessage => '取消后本次任务不再提醒，也不会计入完成数量。';

  @override
  String get taskDeleteMessage => '删除后将取消所有未处理的提醒，并停止后续周期生成；已完成的历史记录会保留。';

  @override
  String get commonCancelDone => '已取消';

  @override
  String get taskDeleteConfirmTitle => '删除任务';

  @override
  String get taskCancelConfirmTitle => '取消本次任务';

  @override
  String get taskStopRepeatConfirmTitle => '停止重复提醒';

  @override
  String get snoozeTitle => '稍后提醒';

  @override
  String get taskCancelThis => '取消本次任务';

  @override
  String get taskStopRepeat => '停止重复提醒';

  @override
  String get snoozedMessage => '已设置稍后提醒';

  @override
  String get taskCancelled => '已取消本次任务';

  @override
  String get taskDeleted => '任务已删除';

  @override
  String get repeatStopped => '已停止重复提醒';

  @override
  String get stopRepeat => '停止重复提醒';

  @override
  String get stopRepeatConfirm => '停止后将不再生成后续周期任务，已存在的待处理任务仍可继续处理。';

  @override
  String get snoozeDescription => '延迟只影响本次提醒，不改变任务的重复规则';

  @override
  String get commonSnooze => '稍后提醒';

  @override
  String get taskCompleted => '已标记为完成';

  @override
  String get notifChannelName => '工具匣提醒';

  @override
  String get notifChannelDescription => '待办与周期任务的定时提醒通知';

  @override
  String get notifActionComplete => '已处理';

  @override
  String get notifActionSnooze => '稍后提醒';

  @override
  String get notifActionOpen => '查看任务';

  @override
  String get notifTestTitle => '测试提醒';

  @override
  String get notifTestBody => '如果你看到这条通知，说明本地通知渠道与权限正常。';

  @override
  String notifOverdueTitle(int count) {
    return '有 $count 个待办已逾期';
  }

  @override
  String get notifOverdueBody => '打开应用查看并处理。为避免打扰，逾期提醒仅汇总发送一次。';

  @override
  String notifPlannedAt(String time) {
    return '计划时间：$time';
  }

  @override
  String notifReconcileSummary(
    int registered,
    int deferred,
    int cancelled,
    int expired,
    int waiting,
    int failed,
  ) {
    return '注册 $registered · 降级 $deferred · 清理 $cancelled · 逾期 $expired · 等待 $waiting · 失败 $failed';
  }

  @override
  String get notifHealthTitle => '提醒健康检查';

  @override
  String get notifHealthRefreshTip => '刷新';

  @override
  String get notifHealthLoading => '正在检查提醒状态…';

  @override
  String get notifHealthLoadFailed => '检查失败，请稍后重试';

  @override
  String get notifHealthRequestNoResult => '申请失败：未获得系统返回结果，请重试或手动前往系统设置开启';

  @override
  String get notifSectionPermission => '权限与系统限制';

  @override
  String get notifSectionSchedule => '调度概览';

  @override
  String get notifSectionActions => '可执行操作';

  @override
  String get notifPermissionLabel => '通知权限';

  @override
  String get notifPermissionCheckFailed => '检查失败，请重试';

  @override
  String get notifPermissionOn => '已开启';

  @override
  String get notifPermissionOff => '未开启';

  @override
  String get notifPermissionPlatformUnsupported => '当前平台不支持本地通知';

  @override
  String get notifExactAlarmLabel => '精确闹钟';

  @override
  String get notifExactAlarmIos => 'iOS 使用系统通知，无需该权限';

  @override
  String get notifExactAlarmSdkOld => '当前系统无需额外授权';

  @override
  String get notifExactAlarmGranted => '已授权';

  @override
  String get notifExactAlarmNotGranted => '未授权，提醒可能延后';

  @override
  String get notifBatteryLabel => '电池优化';

  @override
  String get notifBatteryIosUnknown => '未知（iOS 无对应设置）';

  @override
  String get notifBatteryUnknown => '未知（当前机型无法检测）';

  @override
  String get notifBatteryIgnored => '已忽略电池优化';

  @override
  String get notifBatteryRestricted => '受电池优化限制，可能延后提醒';

  @override
  String get notifBackgroundLabel => '后台限制';

  @override
  String get notifBackgroundUnknown => '未知（厂商后台策略无法通过系统接口检测）';

  @override
  String get notifBackgroundRestricted => '系统限制了后台运行';

  @override
  String get notifBackgroundUnrestricted => '未限制';

  @override
  String get notifTimezoneLabel => '设备时区';

  @override
  String get notifSystemVersionLabel => '系统版本';

  @override
  String get notifServiceLabel => '通知服务';

  @override
  String get notifServiceReady => '已初始化';

  @override
  String get notifServiceNotReady => '未初始化（提醒不可用）';

  @override
  String get notifOpenTasksLabel => '待提醒任务';

  @override
  String get notifRegisteredLabel => '已注册通知';

  @override
  String get notifWaitingLabel => '等待调度';

  @override
  String get notifDeferredLabel => '降级提醒';

  @override
  String get notifFailedLabel => '调度失败';

  @override
  String notifOpenTasksCount(int count) {
    return '$count 条未处理';
  }

  @override
  String notifRegisteredCount(int count) {
    return '$count 条（仅代表已注册，不代表已送达）';
  }

  @override
  String notifCountPlain(int count) {
    return '$count 条';
  }

  @override
  String notifDeferredCount(int count) {
    return '$count 条（非精确）';
  }

  @override
  String get notifLastSyncLabel => '最近同步';

  @override
  String get notifNeverSynced => '尚未同步';

  @override
  String get notifSyncResultLabel => '同步结果';

  @override
  String get notifNextReminderLabel => '下一次提醒';

  @override
  String get notifNoNextReminder => '暂无计划提醒';

  @override
  String get notifRequestPermission => '申请通知权限';

  @override
  String get notifBatteryWhitelist => '电池优化白名单';

  @override
  String get notifOpenSettings => '打开通知设置';

  @override
  String get notifSendTest => '发送测试通知';

  @override
  String get notifRepairNow => '立即修复通知';

  @override
  String notifFailureLogCount(int count) {
    return '调度异常记录（$count）';
  }

  @override
  String get notifPermissionVsExactHint =>
      '通知权限与精确闹钟是两回事：前者控制能否发通知，后者决定提醒能否准点。Android 12 以下不需要精确闹钟授权。';

  @override
  String get notifRegisteredDisclaimer =>
      '「已注册」只表示通知已交给系统调度，不能证明一定送达。Android 强制停止应用、厂商后台清理、关闭通知权限或撤销精确闹钟权限后，提醒可能延迟或不送达；iOS 长期不打开 App 时，待调度通知上限为 64 条，本应用保留最近 60 条并采用滚动调度。';

  @override
  String get notifPermissionGrantedToast => '通知权限已开启';

  @override
  String get notifPermissionDeniedToast => '未获得通知权限，请在系统设置中手动开启';

  @override
  String get notifBatterySettingsOpenedToast => '已跳转电池优化设置';

  @override
  String get notifBatterySettingsManualToast => '当前设备不支持自动跳转，请手动在系统设置中允许后台运行';

  @override
  String notifOpenSettingsFailed(String app) {
    return '无法自动打开设置，请手动进入「系统设置 → 通知 → $app」';
  }

  @override
  String get notifTestSentToast => '测试通知已发送，若未看到请检查通知权限与免打扰设置';

  @override
  String notifRepairPartial(int failed) {
    return '修复完成，仍有 $failed 条失败';
  }

  @override
  String notifRepaired(String summary) {
    return '通知已校准：$summary';
  }

  @override
  String get notifRepairFailed => '修复失败，请稍后重试';

  @override
  String get notifFailureLogTitle => '调度异常记录';

  @override
  String get notifNoFailures => '暂无调度失败记录';

  @override
  String notifFailureLine(String time, int count) {
    return '提醒 $time · 失败 $count 次';
  }

  @override
  String get notifRetryPermissionCheck => '重试权限检查';

  @override
  String get notifExactAlarmGrantedButton => '精确闹钟已授权';

  @override
  String get notifOpeningSettings => '正在打开系统设置…';

  @override
  String get notifRequestAlarmPermission => '申请闹钟授权';

  @override
  String get notifExactAlarmNoNeedPlatform => '当前平台不需要精确闹钟权限';

  @override
  String get notifExactAlarmNoNeedSdk => '当前系统（Android 12 以下）无需额外授权';

  @override
  String get notifExactAlarmAlreadyOn => '精确闹钟权限已开启';

  @override
  String get notifExactAlarmJustOn => '精确闹钟权限已开启，正在校准提醒';

  @override
  String get notifExactAlarmStillOff => '尚未开启精确闹钟权限，提醒可能延后；可再次点击申请，或到系统设置手动开启';

  @override
  String get notifExactAlarmOpenedSettings =>
      '已打开系统授权页面，开启后返回应用会自动刷新；若已开启仍提示未授权，请到系统设置手动检查';

  @override
  String get notifExactAlarmAppDetails =>
      '已打开应用详情页，请进入「闹钟和提醒」手动允许；不同厂商路径可能为「权限管理 → 特殊权限」';

  @override
  String get notifExactAlarmUnavailable =>
      '无法打开系统授权页面，请手动进入「设置 → 应用 → 工具匣 → 权限」开启闹钟和提醒';

  @override
  String get notifInitFailed => '通知服务初始化失败，提醒功能可能无法正常工作';

  @override
  String get notifScheduleFailed => '提醒注册失败，请检查通知权限';

  @override
  String get notifTimePassed => '提醒时间已过，无法注册通知';

  @override
  String get notifTestFailed => '测试通知发送失败，请检查通知权限';

  @override
  String get notifErrorExactAlarmDegraded => '未获得精确闹钟权限，系统可能延后送达';

  @override
  String get mfaBackupTitle => '加密备份与恢复';

  @override
  String get mfaBackupIntro =>
      '验证器备份与普通数据备份完全独立。文件使用 AES-256-GCM 加密，密码由你保管；本应用不保存密码，忘记密码将无法恢复。换机后请及时重新导出备份。';

  @override
  String get mfaBackupExportSection => '导出加密备份';

  @override
  String get mfaBackupPasswordLabel => '备份密码';

  @override
  String get mfaBackupPasswordHint => '至少 8 位，建议包含大小写字母、数字与符号';

  @override
  String get mfaBackupPasswordConfirmLabel => '再次输入密码';

  @override
  String get mfaBackupExportAction => '导出加密备份';

  @override
  String get mfaBackupPasswordTooShort => '备份密码至少 8 位';

  @override
  String get mfaBackupPasswordMismatch => '两次输入的密码不一致';

  @override
  String get mfaBackupConfirmExportTitle => '确认导出验证器备份';

  @override
  String get mfaBackupConfirmExportMessage =>
      '备份文件包含你的 MFA 密钥，任何人获得该文件并知道密码即可生成验证码。密码丢失后无法恢复，本应用不会保存备份密码。';

  @override
  String get mfaBackupConfirmExportAction => '我已了解，导出';

  @override
  String get mfaBackupExportedToast => '备份已导出';

  @override
  String get mfaBackupExportedTitle => '备份文件已保存到应用私有目录';

  @override
  String get mfaBackupCopyPath => '复制路径';

  @override
  String get mfaBackupPathCopied => '路径已复制';

  @override
  String get mfaBackupTransferHint => '建议把文件转移到安全位置（如加密 U 盘），并删除设备上的多余副本。';

  @override
  String get mfaBackupImportSection => '从备份恢复';

  @override
  String get mfaBackupPickFile => '选择备份文件';

  @override
  String get mfaBackupPickFileDialog => '选择验证器备份文件';

  @override
  String get mfaBackupFileInfoTitle => '文件信息';

  @override
  String get mfaBackupFormatVersion => '格式版本';

  @override
  String get mfaBackupAppVersion => '应用版本';

  @override
  String get mfaBackupCreatedAt => '创建时间';

  @override
  String get mfaBackupAccountCount => '账号数量';

  @override
  String get mfaBackupFileSize => '文件大小';

  @override
  String get mfaBackupPasswordRequired => '请输入备份密码';

  @override
  String get mfaBackupDecryptAction => '解密并恢复';

  @override
  String get mfaBackupImportDoneTitle => '恢复完成';

  @override
  String get mfaBackupImportDoneAction => '知道了';

  @override
  String get mfaBackupVerifyToExport => '验证身份以导出验证器加密备份';

  @override
  String get mfaBackupVerifyToImport => '验证身份以恢复验证器备份';

  @override
  String get commonListSeparator => '，';

  @override
  String errAiOutboundBlocked(String kinds) {
    return '内容中包含疑似认证凭证（$kinds），为避免凭证泄露已阻止发送。请移除相关链接、密钥或私钥后重试。';
  }

  @override
  String get errAiKeyInvalid => 'API Key 无效或没有访问权限，请检查配置';

  @override
  String get errAiQuotaExhausted => '账户余额不足，请充值后重试';

  @override
  String get errAiRateLimited => '请求过于频繁或额度受限，请稍后再试';

  @override
  String get errAiEndpointNotFound => '接口地址或模型不存在，请检查 Base URL 与模型名称';

  @override
  String errAiServerUnavailable(String status) {
    return 'AI 服务暂时不可用（$status），请稍后重试';
  }

  @override
  String get errAiServerError => 'AI 服务返回错误';

  @override
  String get errAiTimeout => 'AI 请求超时，请检查网络或调大超时时间';

  @override
  String get errAiNetwork => '无法连接到 AI 服务，请检查网络与 Base URL';

  @override
  String get errAiCancelled => '已停止生成';

  @override
  String get errAiFailed => 'AI 请求失败，请稍后重试';

  @override
  String get errAiBadResponse => 'AI 服务返回了无法识别的数据';

  @override
  String get errAiNoChoices => 'AI 服务未返回有效回复';

  @override
  String get errAiEmptyStream => 'AI 服务未返回数据流';

  @override
  String get errAiNoReply => 'AI 多次查询后仍未生成回复，请换一种问法重试';

  @override
  String get errAiStreamNotSupported => 'AI 服务不支持流式返回';

  @override
  String errDbVersionDowngrade(String file, String code) {
    return '本地数据库版本（v$file）高于当前应用（v$code），请安装新版本后再打开；现有数据保持原样未改动。';
  }

  @override
  String errDbVersionMissingMigration(String file, String code) {
    return '缺少从 v$file 升级到 v$code 的迁移脚本，无法打开数据库；现有数据保持原样未改动。';
  }

  @override
  String get errMfaLocked => '验证器已锁定，请先验证身份';

  @override
  String get errMfaSecretMissing => '本地密钥缺失，该账号无法生成验证码，请重新录入或从加密备份恢复';

  @override
  String get errMfaExportNeedsReauth => '导出全部密钥属于高风险操作，请重新验证身份后再导出';

  @override
  String get errMfaExportSessionExpired => '导出期间身份验证已失效，请重新验证身份后再导出';

  @override
  String mfaImportRestored(int count) {
    return '已恢复 $count 个账号';
  }

  @override
  String mfaImportSkipped(int count) {
    return '跳过重复 $count 个';
  }

  @override
  String mfaImportFailed(int count) {
    return '失败 $count 个';
  }

  @override
  String mfaImportFavorites(int count) {
    return '收藏状态未能应用 $count 个';
  }

  @override
  String restoreSummaryImported(int count) {
    return '已合并 $count 条记录';
  }

  @override
  String restoreSummarySkipped(int count) {
    return '跳过已存在 $count 条';
  }

  @override
  String restoreSummaryFilesRestored(int count) {
    return '恢复附件 $count 个';
  }

  @override
  String restoreSummaryFilesSkipped(int count) {
    return '附件已存在 $count 个';
  }

  @override
  String restoreSummaryFilesFailed(int count) {
    return '附件失败 $count 个';
  }

  @override
  String restoreSummaryFilesConflict(int count) {
    return '附件冲突 $count 个（已保留本地文件）';
  }

  @override
  String get restoreSummaryNotificationsPending => '提醒待重新同步';

  @override
  String get restoreSummaryFtsPending => '搜索索引待重建';

  @override
  String get restoreSummaryPartial => '部分成功，请查看提示';

  @override
  String restoreWarningAttachmentsFailed(int count) {
    return '有 $count 个附件未能写入，相关文档的附件可能暂时无法打开';
  }

  @override
  String restoreWarningAttachmentConflicts(int count) {
    return '有 $count 个附件与本地同名文件内容不同，已保留本地文件；如需备份版本请手动处理';
  }

  @override
  String get restoreWarningFtsFailed => '知识库全文索引重建失败，搜索可能不完整；重新打开应用后会再试一次';

  @override
  String get restoreWarningNotifications => '备份数据已恢复，但本地提醒需要重新同步（可在设置中手动校准）';

  @override
  String get errMfaReplaceInProgress => '该账号正在更换密钥，请稍后重试';

  @override
  String get errMfaReplaceStale => '账号信息已被其他操作修改，请刷新后重试';

  @override
  String get errMfaAccountDeleted => '账号已被删除，无法更换密钥';

  @override
  String get errMfaSecretReplaceFailed => '保存新密钥失败，原密钥保持不变，请检查系统安全存储后重试';

  @override
  String get errMfaParamCommitFailed => '更新账号参数失败，原密钥与旧参数仍然可用，请重试';
}
