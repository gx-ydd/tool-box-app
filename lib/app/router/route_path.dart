/// 路由路径常量。
///
/// 路由采用 go_router 手写配置，路径集中在此处管理，避免散落字符串。
class RoutePath {
  RoutePath._();

  /// Tab 1：待处理任务。
  static const String pending = '/pending';

  /// Tab 2：全部任务。
  static const String allTasks = '/all';

  /// Tab 3：AI 助手。
  static const String assistant = '/assistant';

  /// 新建任务。
  static const String taskNew = '/task/new';

  /// IT 资产列表。
  static const String assets = '/assets';

  /// 资产识别（拍照 / 相册）。
  static const String assetImport = '/assets/import';

  /// 资产识别结果预览。
  static const String assetReview = '/assets/review';

  /// 资产详情（参数为资产 ID）。
  static String assetDetailOf(String id) => '/assets/$id';

  /// 设置。
  static const String settings = '/settings';

  /// AI 服务配置。
  static const String aiSettings = '/settings/ai';

  /// 提醒健康检查。
  static const String notificationHealth = '/settings/notifications';

  /// 任务分类管理。
  static const String categories = '/settings/categories';

  /// 新增任务分类。
  static const String categoryNew = '/settings/categories/new';

  /// 编辑任务分类（参数为分类 ID）。
  static String categoryEditOf(String id) => '/settings/categories/$id';

  /// 任务详情（参数为执行记录 ID）。
  static String taskDetailOf(String instanceId) => '/task/$instanceId';

  /// 编辑任务（参数为任务定义 ID）。
  static String taskEditOf(String taskId) => '/task/$taskId/edit';
}
