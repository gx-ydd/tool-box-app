/// 应用级常量集中管理，避免魔法数字散落在业务代码中。
class AppConstants {
  const AppConstants._();

  static const String appName = '运维任务';
  static const String appVersion = '3.1.5';

  /// 本地数据库文件名。
  static const String databaseName = 'zodiac_ops.db';

  /// 数据库版本号。新增迁移脚本时必须同步递增。
  static const int databaseVersion = 4;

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
}
