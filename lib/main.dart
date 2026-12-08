import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'app/app.dart';
import 'app/providers/app_providers.dart';
import 'app/services/startup_maintenance_service.dart';
import 'core/constants/app_constants.dart';
import 'core/constants/storage_keys.dart';
import 'core/database/app_database.dart';
import 'core/exceptions/app_exception.dart';
import 'core/localization/app_l10n.dart';
import 'core/localization/app_locale.dart';
import 'core/localization/locale_resolver.dart';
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
  _installGlobalErrorHandlers();
  // 日期/时间本地化数据：中英文都需要预加载，切换语言时不重新初始化。
  await initializeDateFormatting('zh_CN');
  initializeDateFormatting('en_US');
  Intl.defaultLocale = 'en_US';

  try {
    final database = await AppDatabase.open();

    final timezoneService = TimezoneService();
    await timezoneService.initialize();

    final storageService = await StorageService.create();
    final secureStorageService = SecureStorageService();
    // 启动维护与运行期识别流程共用同一个临时文件登记实例，
    // 保证「正在使用的文件不清理」在整条链路上一致生效。
    final tempFileService = TempFileService();

    // 语言必须在通知服务初始化之前确定：通知文案、渠道描述都在此之后生成。
    _applyStartupLocale(storageService);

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
    // 界面只展示业务可读提示；原始异常与堆栈只进日志。
    runApp(
      BootstrapErrorApp(
        message: userMessageOf(
          error,
          fallback: AppL10n.strings.errorBootstrapFailed,
        ),
      ),
    );
  }
}

/// 依据用户语言偏好与系统语言确定启动语言。
///
/// 必须在通知服务初始化之前执行：通知渠道描述、提醒标题都在启动阶段生成，
/// 晚于此处会把上一语言的文案写进已注册的通知。
void _applyStartupLocale(StorageService storage) {
  final preference = AppLocalePreference.fromWire(
    storage.getString(StorageKeys.appLocale),
  );
  final locale = LocaleResolver.effectiveLocale(
    preference: preference,
    platformLocales: WidgetsBinding.instance.platformDispatcher.locales,
  );
  AppL10n.sync(locale);
  Intl.defaultLocale = AppL10n.locale.toLanguageTag();
}

/// 安装全局异常处理。
///
/// 注意：全局捕获只用于**记录与诊断**，不代表异常已被修复。
/// - 框架异常（build/layout/paint）：日志脱敏后输出，Release 不弹红屏；
/// - 异步未捕获异常：统一记录，避免静默崩溃；
/// - Release 下 ErrorWidget 替换为可读占位，不向用户展示堆栈。
void _installGlobalErrorHandlers() {
  FlutterError.onError = (details) {
    LoggerUtils.e(
      'Flutter 框架异常',
      error: details.exception,
      stackTrace: details.stack,
    );
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (error, stackTrace) {
    LoggerUtils.e('未捕获的异步异常', error: error, stackTrace: stackTrace);
    // 已记录，返回 true 避免进程被默认处理器终止。
    return true;
  };

  if (!kDebugMode) {
    ErrorWidget.builder = (details) => const _SafeErrorPlaceholder();
  }
}

/// Release 下的错误占位：不展示异常文本与堆栈。
class _SafeErrorPlaceholder extends StatelessWidget {
  const _SafeErrorPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFFF5F5F5),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            '该部分内容暂时无法显示',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xFF757575)),
          ),
        ),
      ),
    );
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
