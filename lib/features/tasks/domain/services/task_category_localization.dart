import '../../../../l10n/generated/app_localizations.dart';
import '../../data/models/builtin_categories.dart';
import '../../data/models/task_category.dart';
import '../../data/models/task_instance.dart';

/// 内置任务分类的显示名本地化。
///
/// 为什么不能直接改数据库里的分类名：
/// - `task_categories.name` 是**用户可编辑的业务数据**，还可能被写进
///   执行记录快照（`task_instances.category_name_snapshot`），
///   直接批量 UPDATE 会污染历史记录；
/// - 语言切换不应该产生任何写操作，也不应该出现中英文两套分类记录。
///
/// 因此这里采用「稳定 ID + 种子名比对」的只读映射：
/// 1. `is_system = 1` 且当前名称仍等于种子中文名 → 视为用户未改名，按语言显示；
/// 2. 用户改过名（`is_system = 1` 但名称已变） → 保留用户名称；
/// 3. 用户自建分类（`is_system = 0`） → 永远保留原名称，绝不翻译。
class TaskCategoryLocalization {
  TaskCategoryLocalization._();

  /// 稳定分类 ID → 种子中文名。
  ///
  /// 这份表只用于**识别「未被用户改名」**，显示文本来自 ARB 资源。
  /// 新增内置分类时必须同时更新这里与 `BuiltinCategories.build`。
  static final Map<String, String> seedNames = <String, String>{
    for (final category in BuiltinCategories.build())
      category.id: category.name,
  };

  /// 分类显示名称。
  static String nameOf(TaskCategory category, AppLocalizations l10n) {
    if (!category.isSystem) return category.name;
    final seed = seedNames[category.id];
    if (seed == null || seed != category.name) return category.name;
    return _byId(category.id, l10n, name: true) ?? category.name;
  }

  /// 分类显示描述。
  static String descriptionOf(TaskCategory category, AppLocalizations l10n) {
    final fallback = category.description ?? '';
    if (!category.isSystem) return fallback;
    final seed = seedNames[category.id];
    if (seed == null || seed != category.name) return fallback;
    return _byId(category.id, l10n, name: false) ?? fallback;
  }

  /// 执行记录里的分类快照：命中内置种子名时按当前语言显示，否则原样展示。
  ///
  /// 快照本身不回写数据库，历史记录仍保留用户当时看到的名称。
  ///
  /// V3.4.1（R06）修正：**不再**只凭中文名称在全表里比对。
  /// 「名称相同」不等于「来自内置分类」——用户完全可以自建一个
  /// 叫「SSL 证书」的分类，仅按名称匹配会把它错误地翻译成英文。
  /// 现在的判定必须同时满足：
  /// 1. 快照所属的 `category_id` 是内置稳定 ID；
  /// 2. 快照名仍等于该 ID 的种子名（用户没改过内置分类名）。
  /// 任一条件不成立就保留原始快照，绝不猜测。
  static String snapshotLabel(TaskInstance instance, AppLocalizations l10n) {
    final snapshot = instance.categoryNameSnapshot;
    if (snapshot == null || snapshot.isEmpty) return l10n.taskCategoryOtherName;
    final seed = seedNames[instance.categoryId];
    if (seed == null || seed != snapshot) return snapshot;
    return _byId(instance.categoryId, l10n, name: true) ?? snapshot;
  }

  static String? _byId(String id, AppLocalizations l10n, {required bool name}) {
    switch (id) {
      case 'ssl_certificate':
        return name
            ? l10n.taskCategorySslCertificateName
            : l10n.taskCategorySslCertificateDesc;
      case 'server_renewal':
        return name
            ? l10n.taskCategoryServerRenewalName
            : l10n.taskCategoryServerRenewalDesc;
      case 'domain_renewal':
        return name
            ? l10n.taskCategoryDomainRenewalName
            : l10n.taskCategoryDomainRenewalDesc;
      case 'cloud_resource_renewal':
        return name
            ? l10n.taskCategoryCloudResourceRenewalName
            : l10n.taskCategoryCloudResourceRenewalDesc;
      case 'software_license_renewal':
        return name
            ? l10n.taskCategorySoftwareLicenseRenewalName
            : l10n.taskCategorySoftwareLicenseRenewalDesc;
      case 'server_inspection':
        return name
            ? l10n.taskCategoryServerInspectionName
            : l10n.taskCategoryServerInspectionDesc;
      case 'database_inspection':
        return name
            ? l10n.taskCategoryDatabaseInspectionName
            : l10n.taskCategoryDatabaseInspectionDesc;
      case 'data_backup_check':
        return name
            ? l10n.taskCategoryDataBackupCheckName
            : l10n.taskCategoryDataBackupCheckDesc;
      case 'data_restore_drill':
        return name
            ? l10n.taskCategoryDataRestoreDrillName
            : l10n.taskCategoryDataRestoreDrillDesc;
      case 'system_patch':
        return name
            ? l10n.taskCategorySystemPatchName
            : l10n.taskCategorySystemPatchDesc;
      case 'security_scan':
        return name
            ? l10n.taskCategorySecurityScanName
            : l10n.taskCategorySecurityScanDesc;
      case 'account_permission_audit':
        return name
            ? l10n.taskCategoryAccountPermissionAuditName
            : l10n.taskCategoryAccountPermissionAuditDesc;
      case 'credential_rotation':
        return name
            ? l10n.taskCategoryCredentialRotationName
            : l10n.taskCategoryCredentialRotationDesc;
      case 'log_disk_cleanup':
        return name
            ? l10n.taskCategoryLogDiskCleanupName
            : l10n.taskCategoryLogDiskCleanupDesc;
      case 'network_device_inspection':
        return name
            ? l10n.taskCategoryNetworkDeviceInspectionName
            : l10n.taskCategoryNetworkDeviceInspectionDesc;
      case 'app_health_check':
        return name
            ? l10n.taskCategoryAppHealthCheckName
            : l10n.taskCategoryAppHealthCheckDesc;
      case 'performance_capacity_check':
        return name
            ? l10n.taskCategoryPerformanceCapacityCheckName
            : l10n.taskCategoryPerformanceCapacityCheckDesc;
      case 'disaster_recovery_drill':
        return name
            ? l10n.taskCategoryDisasterRecoveryDrillName
            : l10n.taskCategoryDisasterRecoveryDrillDesc;
      case TaskCategory.otherId:
        return name ? l10n.taskCategoryOtherName : l10n.taskCategoryOtherDesc;
      default:
        // 未知系统分类：交给调用方兜底（此处不应发生）。
        return null;
    }
  }
}
