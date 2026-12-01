import '../dao/task_action_log_dao.dart';
import '../dao/task_dao.dart';
import '../dao/task_instance_dao.dart';
import '../models/task_action_log.dart';
import '../models/task_definition.dart';
import '../models/task_instance.dart';
import '../models/task_query.dart';

/// 任务只读仓储：为 UI 与 AI 提供统一的查询入口。
///
/// 写操作由 `TaskService` 负责，避免读写职责混杂。
class TaskRepository {
  TaskRepository({
    required TaskDao taskDao,
    required TaskInstanceDao instanceDao,
    required TaskActionLogDao logDao,
  }) : _taskDao = taskDao,
       _instanceDao = instanceDao,
       _logDao = logDao;

  final TaskDao _taskDao;
  final TaskInstanceDao _instanceDao;
  final TaskActionLogDao _logDao;

  Future<TaskStats> stats({DateTime? now}) => _instanceDao.stats(now: now);

  Future<List<TaskInstance>> openInstances({int limit = 500}) =>
      _instanceDao.findOpen(limit: limit);

  Future<List<TaskInstance>> page(TaskQuery query) =>
      _instanceDao.queryPage(query);

  Future<int> count(TaskQuery query) => _instanceDao.countQuery(query);

  Future<TaskInstance?> findInstance(String id) => _instanceDao.findById(id);

  Future<TaskDefinition?> findDefinition(String id) => _taskDao.findById(id);

  Future<List<TaskDefinition>> activeDefinitions() => _taskDao.findActive();

  Future<List<TaskDefinition>> activeRecurringDefinitions() =>
      _taskDao.findActiveRecurring();

  Future<List<TaskActionLog>> actionLogs(String instanceId) =>
      _logDao.findByInstance(instanceId);

  Future<List<TaskInstance>> historyOfTask(String taskId) =>
      _instanceDao.findByTask(taskId);

  Future<List<TaskInstance>> between(
    DateTime from,
    DateTime to, {
    Set<TaskStatus> statuses = const <TaskStatus>{},
    int limit = 200,
  }) => _instanceDao.findBetween(from, to, statuses: statuses, limit: limit);

  Future<List<TaskInstance>> search(String keyword, {int limit = 50}) =>
      _instanceDao.searchByKeyword(keyword, limit: limit);

  Future<Map<String, int>> countByStatus({DateTime? from, DateTime? to}) =>
      _instanceDao.countByStatus(from: from, to: to);

  Future<int> countAll() => _instanceDao.countAll();
}
