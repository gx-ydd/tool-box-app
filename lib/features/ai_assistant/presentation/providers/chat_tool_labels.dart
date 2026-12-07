import '../../../../core/constants/app_strings.dart';
import '../../domain/ai_tool_registry.dart';

/// 工具调用时展示给用户的提示文案。
///
/// 之前这段 60 行的 switch 写在 `ChatNotifier` 内部，既不好测也没法在
/// 其他入口（如悬浮窗）复用。抽成纯函数后：
/// - 新增工具时只需要在这里补一行；
/// - 文案与工具名一一对应，不会出现「查了知识库却提示正在查任务」。
String chatToolLabel(String name) {
  switch (name) {
    case AiToolRegistry.getTodayTasks:
      return '正在查询今日任务…';
    case AiToolRegistry.getTasksByDate:
    case AiToolRegistry.getTasksByDateRange:
      return '正在查询指定日期的任务…';
    case AiToolRegistry.getOverdueTasks:
      return '正在查询逾期任务…';
    case AiToolRegistry.getPendingTasks:
      return '正在查询待处理任务…';
    case AiToolRegistry.searchTasks:
      return '正在搜索任务…';
    case AiToolRegistry.getTaskStatistics:
      return '正在统计任务完成情况…';
    case AiToolRegistry.getPlannedRecurringTasks:
      return '正在推算周期任务计划…';
    case AiToolRegistry.getTaskDetails:
      return '正在查询任务详情…';
    case AiToolRegistry.getTaskCategories:
    case AiToolRegistry.getCategoryDetails:
    case AiToolRegistry.getCategoryDefaultReminder:
      return '正在查询任务分类…';
    case AiToolRegistry.prepareCreateTask:
    case AiToolRegistry.prepareBatchCreateTasks:
      return '正在准备新增任务计划…';
    case AiToolRegistry.prepareUpdateTask:
      return '正在准备修改任务计划…';
    case AiToolRegistry.prepareDeleteTask:
    case AiToolRegistry.prepareBatchDeleteTasks:
      return '正在准备删除任务计划…';
    case AiToolRegistry.prepareCompleteTask:
      return '正在准备完成操作…';
    case AiToolRegistry.prepareSnoozeTask:
      return '正在准备延迟操作…';
    case AiToolRegistry.prepareCreateNextTask:
    case AiToolRegistry.prepareCompleteAndCreateNext:
      return '正在准备下次待办计划…';
    case AiToolRegistry.getKnowledgeCategories:
      return '正在查询知识分类…';
    case AiToolRegistry.searchKnowledge:
      return '正在检索知识库…';
    case AiToolRegistry.getKnowledgeDocument:
    case AiToolRegistry.getRelatedKnowledge:
      return '正在读取知识文档…';
    case AiToolRegistry.getAssetRelatedKnowledge:
    case AiToolRegistry.getTaskRelatedKnowledge:
      return '正在查询相关知识…';
    case AiToolRegistry.prepareCreateKnowledge:
      return '正在准备新增知识计划…';
    case AiToolRegistry.prepareUpdateKnowledge:
      return '正在准备修改知识计划…';
    case AiToolRegistry.prepareDeleteKnowledge:
      return '正在准备删除知识计划…';
    case AiToolRegistry.prepareCreateTaskFromKnowledge:
      return '正在准备知识转任务计划…';
    case AiToolRegistry.prepareLinkKnowledgeToAsset:
    case AiToolRegistry.prepareLinkKnowledgeToTask:
      return '正在准备知识关联计划…';
    default:
      return AppStrings.queryingTasks;
  }
}
