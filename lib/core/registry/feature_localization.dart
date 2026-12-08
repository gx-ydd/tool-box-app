import '../../l10n/generated/app_localizations.dart';
import 'feature_descriptor.dart';
import 'feature_registry.dart';

/// `FeatureRegistry` 的显示名称/描述本地化。
///
/// 约定：
/// - **moduleId 是稳定业务标识，永不随语言变化**：`tool_favorites`、
///   使用统计、深链都只认 moduleId；
/// - 注册表里的 `name` / `description` 仅作兜底（旧数据、日志、测试断言），
///   界面一律取本文件的本地化结果；
/// - 新增工具必须同时在 `feature_registry.dart` 与这里补一行，
///   `test/l10n_coverage_test.dart` 会检查遗漏。
String localizedFeatureName(
  FeatureDescriptor descriptor,
  AppLocalizations l10n,
) {
  switch (descriptor.moduleId) {
    case FeatureRegistry.pendingTasks:
      return l10n.featurePendingTasksName;
    case FeatureRegistry.allTasks:
      return l10n.featureAllTasksName;
    case FeatureRegistry.newTask:
      return l10n.featureNewTaskName;
    case FeatureRegistry.calendar:
      return l10n.featureCalendarName;
    case FeatureRegistry.assetList:
      return l10n.featureAssetListName;
    case FeatureRegistry.assetOcr:
      return l10n.featureAssetOcrName;
    case FeatureRegistry.assetImport:
      return l10n.featureAssetImportName;
    case FeatureRegistry.taskCategories:
      return l10n.featureTaskCategoriesName;
    case FeatureRegistry.notificationHealth:
      return l10n.featureNotificationHealthName;
    case FeatureRegistry.businessBackup:
      return l10n.featureBusinessBackupName;
    case FeatureRegistry.mfaAuthenticator:
      return l10n.featureMfaName;
    case FeatureRegistry.passwordGenerator:
      return l10n.featurePasswordGeneratorName;
    case FeatureRegistry.hashTool:
      return l10n.featureHashName;
    case FeatureRegistry.qrTool:
      return l10n.featureQrName;
    case FeatureRegistry.sslCheck:
      return l10n.featureSslName;
    case FeatureRegistry.dnsQuery:
      return l10n.featureDnsName;
    case FeatureRegistry.tcpProbe:
      return l10n.featureTcpName;
    case FeatureRegistry.httpProbe:
      return l10n.featureHttpName;
    case FeatureRegistry.subnetCalc:
      return l10n.featureSubnetName;
    case FeatureRegistry.jsonTool:
      return l10n.featureJsonName;
    case FeatureRegistry.base64Tool:
      return l10n.featureBase64Name;
    case FeatureRegistry.urlTool:
      return l10n.featureUrlName;
    case FeatureRegistry.uuidTool:
      return l10n.featureUuidName;
    case FeatureRegistry.timestampTool:
      return l10n.featureTimestampName;
    case FeatureRegistry.cronTool:
      return l10n.featureCronName;
    case FeatureRegistry.jwtTool:
      return l10n.featureJwtName;
    case FeatureRegistry.regexTool:
      return l10n.featureRegexName;
    default:
      return descriptor.name;
  }
}

String localizedFeatureDescription(
  FeatureDescriptor descriptor,
  AppLocalizations l10n,
) {
  switch (descriptor.moduleId) {
    case FeatureRegistry.pendingTasks:
      return l10n.featurePendingTasksDesc;
    case FeatureRegistry.allTasks:
      return l10n.featureAllTasksDesc;
    case FeatureRegistry.newTask:
      return l10n.featureNewTaskDesc;
    case FeatureRegistry.calendar:
      return l10n.featureCalendarDesc;
    case FeatureRegistry.assetList:
      return l10n.featureAssetListDesc;
    case FeatureRegistry.assetOcr:
      return l10n.featureAssetOcrDesc;
    case FeatureRegistry.assetImport:
      return l10n.featureAssetImportDesc;
    case FeatureRegistry.taskCategories:
      return l10n.featureTaskCategoriesDesc;
    case FeatureRegistry.notificationHealth:
      return l10n.featureNotificationHealthDesc;
    case FeatureRegistry.businessBackup:
      return l10n.featureBusinessBackupDesc;
    case FeatureRegistry.mfaAuthenticator:
      return l10n.featureMfaDesc;
    case FeatureRegistry.passwordGenerator:
      return l10n.featurePasswordGeneratorDesc;
    case FeatureRegistry.hashTool:
      return l10n.featureHashDesc;
    case FeatureRegistry.qrTool:
      return l10n.featureQrDesc;
    case FeatureRegistry.sslCheck:
      return l10n.featureSslDesc;
    case FeatureRegistry.dnsQuery:
      return l10n.featureDnsDesc;
    case FeatureRegistry.tcpProbe:
      return l10n.featureTcpDesc;
    case FeatureRegistry.httpProbe:
      return l10n.featureHttpDesc;
    case FeatureRegistry.subnetCalc:
      return l10n.featureSubnetDesc;
    case FeatureRegistry.jsonTool:
      return l10n.featureJsonDesc;
    case FeatureRegistry.base64Tool:
      return l10n.featureBase64Desc;
    case FeatureRegistry.urlTool:
      return l10n.featureUrlDesc;
    case FeatureRegistry.uuidTool:
      return l10n.featureUuidDesc;
    case FeatureRegistry.timestampTool:
      return l10n.featureTimestampDesc;
    case FeatureRegistry.cronTool:
      return l10n.featureCronDesc;
    case FeatureRegistry.jwtTool:
      return l10n.featureJwtDesc;
    case FeatureRegistry.regexTool:
      return l10n.featureRegexDesc;
    default:
      return descriptor.description;
  }
}

/// 工具分组名称（`FeatureGroup.label` 的中文值只作兜底）。
String localizedFeatureGroup(FeatureGroup group, AppLocalizations l10n) {
  switch (group) {
    case FeatureGroup.operations:
      return l10n.featureGroupOperations;
    case FeatureGroup.security:
      return l10n.featureGroupSecurity;
    case FeatureGroup.network:
      return l10n.featureGroupNetwork;
    case FeatureGroup.development:
      return l10n.featureGroupDevelopment;
  }
}

/// 界面上取工具显示名称的简写。
extension FeatureDescriptorL10n on FeatureDescriptor {
  String displayName(AppLocalizations l10n) => localizedFeatureName(this, l10n);

  String displayDescription(AppLocalizations l10n) =>
      localizedFeatureDescription(this, l10n);
}
