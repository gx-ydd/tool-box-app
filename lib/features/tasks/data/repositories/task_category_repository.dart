import '../dao/task_category_dao.dart';
import '../models/task_category.dart';

/// 分类只读仓储：为 UI、任务录入与 AI 提供统一查询入口。
class TaskCategoryRepository {
  TaskCategoryRepository({required TaskCategoryDao dao}) : _dao = dao;

  final TaskCategoryDao _dao;

  /// 全部分类（含停用），按排序号升序。
  Future<List<TaskCategory>> all() => _dao.findAll();

  /// 仅启用分类，用于任务录入选择器。
  Future<List<TaskCategory>> enabled() => _dao.findAll(enabledOnly: true);

  Future<TaskCategory?> find(String id) => _dao.findById(id);

  /// id -> 分类，便于列表批量渲染图标与颜色。
  Future<Map<String, TaskCategory>> map({bool enabledOnly = false}) async {
    final list = await _dao.findAll(enabledOnly: enabledOnly);
    return <String, TaskCategory>{
      for (final category in list) category.id: category,
    };
  }
}
