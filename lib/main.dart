import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'app/app.dart';
import 'app/providers/app_providers.dart';
import 'core/database/app_database.dart';
import 'core/exceptions/app_exception.dart';
import 'core/services/notification_service.dart';
import 'core/services/secure_storage_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/timezone_service.dart';
import 'core/utils/logger_utils.dart';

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
        ],
        child: const ZodiacApp(),
      ),
    );
  } on Object catch (error, stackTrace) {
    LoggerUtils.e('应用初始化失败', error: error, stackTrace: stackTrace);
    runApp(BootstrapErrorApp(message: error.toString()));
  }
}
