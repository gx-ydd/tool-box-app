import 'reminder_unit.dart';
import 'task_category.dart';

/// 内置任务分类种子数据。
///
/// id 为稳定业务标识，写入数据库后不再变更；名称、策略可由用户修改。
/// 这些提醒时间只是**录入建议**，不代表证书/服务的真实到期时间。
class BuiltinCategories {
  BuiltinCategories._();

  /// 全部分类排序后返回（`sort_order` 从 10 开始，留出自定义分类插入空间）。
  static List<TaskCategory> build({DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    var order = 10;
    TaskCategory item(
      String id,
      String name,
      String description,
      String icon,
      int color,
      int? value,
      ReminderUnit unit, {
      int? advanceDays,
    }) {
      final category = TaskCategory(
        id: id,
        name: name,
        description: description,
        icon: icon,
        color: color,
        defaultReminderValue: value,
        defaultReminderUnit: unit,
        defaultReminderHour: 9,
        defaultReminderMinute: 0,
        advanceReminderDays: advanceDays,
        sortOrder: order,
        isSystem: true,
        isEnabled: true,
        createdAt: timestamp,
        updatedAt: timestamp,
      );
      order += 10;
      return category;
    }

    return <TaskCategory>[
      item(
        'ssl_certificate',
        'SSL 证书更换',
        '证书签发、部署与到期更换',
        'certificate',
        0xFFC5221F,
        3,
        ReminderUnit.month,
        advanceDays: 7,
      ),
      item(
        'server_renewal',
        '服务器续费',
        '云主机、物理机、带宽续费',
        'server',
        0xFF2F5FE0,
        1,
        ReminderUnit.year,
        advanceDays: 7,
      ),
      item(
        'domain_renewal',
        '域名续费',
        '域名注册与到期续费',
        'domain',
        0xFF7C3AED,
        1,
        ReminderUnit.year,
        advanceDays: 7,
      ),
      item(
        'cloud_resource_renewal',
        '云服务及资源续费',
        '对象存储、数据库、CDN 等资源续费',
        'cloud',
        0xFF0E7490,
        1,
        ReminderUnit.month,
        advanceDays: 3,
      ),
      item(
        'software_license_renewal',
        '软件授权及许可证续费',
        '商业软件、订阅服务授权续期',
        'license',
        0xFFB45309,
        1,
        ReminderUnit.year,
        advanceDays: 30,
      ),
      item(
        'server_inspection',
        '服务器巡检',
        '登录服务器检查运行状态与资源使用',
        'server',
        0xFF1E7B4D,
        1,
        ReminderUnit.week,
      ),
      item(
        'database_inspection',
        '数据库巡检',
        '连接数、慢查询、主从状态检查',
        'database',
        0xFF0F766E,
        1,
        ReminderUnit.week,
      ),
      item(
        'data_backup_check',
        '数据备份检查',
        '确认备份任务成功与备份文件可读',
        'backup',
        0xFF15803D,
        1,
        ReminderUnit.day,
      ),
      item(
        'data_restore_drill',
        '数据恢复演练',
        '在隔离环境验证备份可恢复',
        'restore',
        0xFF4D7C0F,
        3,
        ReminderUnit.month,
      ),
      item(
        'system_patch',
        '系统更新及补丁安装',
        '操作系统与中间件安全补丁',
        'patch',
        0xFF1D4ED8,
        1,
        ReminderUnit.month,
      ),
      item(
        'security_scan',
        '安全漏洞扫描',
        '主机、应用与依赖漏洞扫描',
        'security',
        0xFFB91C1C,
        1,
        ReminderUnit.month,
      ),
      item(
        'account_permission_audit',
        '账号及权限审计',
        '账号清单、权限最小化核对',
        'audit',
        0xFF6D28D9,
        3,
        ReminderUnit.month,
      ),
      item(
        'credential_rotation',
        '密钥及凭证轮换',
        'API Key、访问密钥、证书私钥轮换',
        'key',
        0xFFA16207,
        3,
        ReminderUnit.month,
      ),
      item(
        'log_disk_cleanup',
        '日志及磁盘空间清理',
        '归档日志、清理临时文件与磁盘水位',
        'cleanup',
        0xFF0F766E,
        1,
        ReminderUnit.month,
      ),
      item(
        'network_device_inspection',
        '网络及设备巡检',
        '交换机、防火墙、链路状态检查',
        'network',
        0xFF0369A1,
        1,
        ReminderUnit.month,
      ),
      item(
        'app_health_check',
        '应用服务健康检查',
        '核心接口、依赖服务可用性验证',
        'health',
        0xFF047857,
        1,
        ReminderUnit.week,
      ),
      item(
        'performance_capacity_check',
        '系统性能及容量检查',
        'CPU、内存、存储容量趋势分析',
        'capacity',
        0xFF4338CA,
        1,
        ReminderUnit.month,
      ),
      item(
        'disaster_recovery_drill',
        '灾备及应急演练',
        '切换演练、应急预案有效性验证',
        'disaster',
        0xFF9F1239,
        6,
        ReminderUnit.month,
      ),
      item(
        TaskCategory.otherId,
        '其他',
        '未归类的运维任务',
        'other',
        0xFF5F6368,
        null,
        ReminderUnit.none,
      ),
    ];
  }

  /// 按 id 索引的内置分类，用于「恢复默认提醒策略」。
  static Map<String, TaskCategory> byId({DateTime? now}) {
    return <String, TaskCategory>{
      for (final category in build(now: now)) category.id: category,
    };
  }
}
