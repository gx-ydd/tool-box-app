package com.example.zodiac

import android.app.ActivityManager
import android.app.AlarmManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 与 Flutter 侧 `SystemSettingsService` 对应的原生能力：
 * 打开通知设置、读取/申请忽略电池优化、读取后台限制。
 *
 * 这些信息用于「提醒健康检查」页面，避免为小功能引入额外插件。
 *
 * 注意：必须继承 FlutterFragmentActivity。local_auth 的 BiometricPrompt 要求
 * 宿主是 FragmentActivity，否则 authenticate() 会抛
 * `LocalAuthException(code uiUnavailable, The current Activity must be a FragmentActivity.)`。
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "app.zodiac/system"

    private companion object {
        const val TAG = "ZodiacSystemSettings"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "openNotificationSettings" -> {
                            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }

                        "androidInfo" -> {
                            result.success(
                                mapOf(
                                    "sdkInt" to Build.VERSION.SDK_INT,
                                    "targetSdk" to applicationInfo.targetSdkVersion,
                                    "packageName" to packageName
                                )
                            )
                        }

                        "openExactAlarmSettings" -> {
                            result.success(openExactAlarmSettings())
                        }

                        "isIgnoringBatteryOptimizations" -> {
                            val powerManager =
                                getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(
                                powerManager.isIgnoringBatteryOptimizations(packageName)
                            )
                        }

                        "requestIgnoreBatteryOptimizations" -> {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        }

                        "isBackgroundRestricted" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                val activityManager =
                                    getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                                result.success(activityManager.isBackgroundRestricted)
                            } else {
                                // 低版本无法检测，返回 null 由界面展示「未知」。
                                result.success(null)
                            }
                        }

                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    Log.e(TAG, "系统设置调用失败: ${call.method}", error)
                    result.error("system_settings_error", error.message, null)
                }
            }
    }

    /**
     * 打开精确闹钟授权页，作为 flutter_local_notifications 的降级方案。
     *
     * 返回：opened / already_granted / unsupported / app_details / unavailable。
     * 逐个尝试不同入口，避免 OEM 定制系统缺少某个 Action 时点击没有任何反应。
     */
    private fun openExactAlarmSettings(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            Log.i(TAG, "Android 12 以下无需精确闹钟授权")
            return "unsupported"
        }
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (alarmManager.canScheduleExactAlarms()) {
            Log.i(TAG, "精确闹钟权限已授予")
            return "already_granted"
        }

        val packageUri = Uri.parse("package:$packageName")
        val candidates = listOf(
            "opened" to Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri),
            "opened" to Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM),
            "app_details" to Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
        )
        for ((code, intent) in candidates) {
            if (startSettingsIntent(intent)) return code
        }
        Log.e(TAG, "无法打开任何精确闹钟授权入口")
        return "unavailable"
    }

    private fun startSettingsIntent(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            Log.i(TAG, "启动系统设置: ${intent.action}")
            startActivity(intent)
            true
        } catch (error: ActivityNotFoundException) {
            Log.w(TAG, "系统设置页面不存在: ${intent.action}", error)
            false
        } catch (error: SecurityException) {
            Log.w(TAG, "没有权限打开系统设置: ${intent.action}", error)
            false
        } catch (error: Exception) {
            Log.e(TAG, "打开系统设置失败: ${intent.action}", error)
            false
        }
    }
}
