import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'app/app.dart';
import 'app/providers/app_providers.dart';
import 'app/services/startup_maintenance_service.dart';
import 'core/constants/app_constants.dart';
import 'core/database/app_database.dart';
import 'core/exceptions/app_exception.dart';
import 'core/services/app_settings_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/secure_storage_service.dart';
import 'core/services/file_storage_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/temp_file_service.dart';
import 'core/services/timezone_service.dart';
import 'core/utils/logger_utils.dart';
import 'features/knowledge_base/data/dao/knowledge_category_dao.dart';
import 'features/knowledge_base/data/dao/knowledge_category_favorite_dao.dart';
import 'features/knowledge_base/data/dao/knowledge_attachment_dao.dart';
import 'features/knowledge_base/data/dao/knowledge_document_dao.dart';
import 'features/knowledge_base/data/dao/knowledge_version_dao.dart';
import 'features/knowledge_base/domain/services/knowledge_attachment_service.dart';
import 'features/knowledge_base/domain/services/knowledge_shortcut_service.dart';
import 'features/workspace/domain/tool_preference_service.dart';
import 'features/workspace/domain/workspace_shortcut_service.dart';

/// 应用入口。
///
/// 启动顺序：日志 → 本地化 → 数据库 → 时区 → 配置存储 → 通知服务 → 启动 UI。
/// 任一基础设施失败时展示兜底错误页，避免白屏。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  LoggerUtils.configure(enableVerbose: kDebugMode);
  await initializeDateFormatting('zh_CN');
  Intl.defaultLocale = 'zh_CN';

  try {
    final database = await AppDatabase.open();

    final timezoneService = TimezoneService();
    await timezoneService.initialize();

    final storageService = await StorageService.create();
    final secureStorageService = SecureStorageService();
    // 启动维护与运行期识别流程共用同一个临时文件登记实例，
    // 保证「正在使用的文件不清理」在整条链路上一致生效。
    final tempFileService = TempFileService();

    // 常用入口初始化：必须在数据库就绪后执行，且失败不能阻塞启动。
    await _initializeDefaultShortcuts(database, storageService);

    // 存储维护：清理上次异常退出残留的临时图片、空白/过期草稿与孤立附件。
    await _runStartupMaintenance(database, tempFileService);

    final notificationService = NotificationService(
      timezoneService: timezoneService,
    );
    try {
      await notificationService.initialize();
    } on AppException catch (error) {
      // 通知不可用不应阻塞 App 启动，进入应用后由横幅提示用户。
      LoggerUtils.w('通知服务不可用：${error.message}');
    }

    runApp(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          timezoneServiceProvider.overrideWithValue(timezoneService),
          storageServiceProvider.overrideWithValue(storageService),
          secureStorageServiceProvider.overrideWithValue(secureStorageService),
          notificationServiceProvider.overrideWithValue(notificationService),
          tempFileServiceProvider.overrideWithValue(tempFileService),
        ],
        child: const ZodiacApp(),
      ),
    );
  } on Object catch (error, stackTrace) {
    LoggerUtils.e('应用初始化失败', error: error, stackTrace: stackTrace);
    runApp(BootstrapErrorApp(message: error.toString()));
  }
}

/// 启动阶段的存储维护（清理缓存与失效记录，不触碰正式业务数据）。
Future<void> _runStartupMaintenance(
  AppDatabase database,
  TempFileService tempFiles,
) async {
  try {
    await StartupMaintenanceService(
      tempFiles: tempFiles,
      draftDao: KnowledgeDraftDao(database.db),
      attachmentService: KnowledgeAttachmentService(
        fileDao: KnowledgeFileDao(database.db),
        attachmentDao: KnowledgeAttachmentDao(database.db),
        fileStorage: FileStorageService(),
        maxAttachmentBytes: () => AppConstants.maxKnowledgeAttachmentBytes,
      ),
    ).run();
  } on Object catch (error) {
    LoggerUtils.w('启动存储维护失败：$error');
  }
}

/// 初始化工作页「我的工具」与知识库首页「常用分类」的默认入口。
///
/// 两个初始化都是幂等且一次性的：数据库写入成功后才记录完成标记，
/// 中途异常不会留下重复数据，也不会在用户主动清空后再次写入默认入口。
/// 失败只记录日志，不阻塞 App 启动。
Future<void> _initializeDefaultShortcuts(
  AppDatabase database,
  StorageService storage,
) async {
  final settings = AppSettingsService(storage);
  try {
    final initialized = await WorkspaceShortcutService(
      preferences: ToolPreferenceService(database.db),
      settings: settings,
    ).ensureInitialized();
    if (initialized) LoggerUtils.i('已写入工作页默认工具入口');
  } on Object catch (error) {
    LoggerUtils.w('工作页默认工具初始化失败：$error');
  }
  try {
    final initialized = await KnowledgeShortcutService(
      favoriteDao: KnowledgeCategoryFavoriteDao(database.db),
      categoryDao: KnowledgeCategoryDao(database.db),
      documentDao: KnowledgeDocumentDao(database.db),
      settings: settings,
    ).ensureInitialized();
    if (initialized) LoggerUtils.i('已写入知识库首页默认常用分类');
  } on Object catch (error) {
    LoggerUtils.w('知识库首页默认分类初始化失败：$error');
  }
}
