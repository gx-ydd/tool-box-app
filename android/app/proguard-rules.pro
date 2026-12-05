# R8 / ProGuard 规则（V3.3.1 应用体积优化）
#
# 背景：
# - Flutter Gradle 插件默认对 release 开启 isMinifyEnabled / isShrinkResources，
#   即 release 构建一定会执行 R8 收缩；
# - `google_mlkit_text_recognition` 在 `TextRecognizer.initialize` 中按脚本类型
#   引用全部语言选项类（latin / chinese / japanese / korean / devanagari），
#   本项目只打包中文模型（`text-recognition-chinese`）与拉丁脚本模型，
#   不存在韩文/日文/天城文 AAR，R8 因此报 “Missing class ...” 并中断构建。
#
# 处理原则：
# - 只对 ML Kit 文本识别相关包放行（-dontwarn 消除缺失类告警）；
# - 保留 OCR 相关的类与成员，避免 R8 移除反射/回调入口导致离线识别失效；
# - 不开启全局 `-dontoptimize`、不使用 `-keep class **`，保持其余代码正常收缩。

# ---------------------------------------------------------------- ML Kit 文本识别
-dontwarn com.google.mlkit.**
-keep class com.google.mlkit.vision.text.** { *; }
-keep class com.google.mlkit.vision.text.chinese.** { *; }
-keep class com.google.mlkit.vision.text.latin.** { *; }

# ML Kit 通用运行时（模型加载、任务的 Task/回调）
-keep class com.google.mlkit.common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text** { *; }

# ---------------------------------------------------------------- Flutter 引擎
# Flutter embedding 的 consumer rules 已覆盖主要入口，这里只保证插件注册不被裁剪。
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.embedding.** { *; }

# Flutter embedding 内置 Play Store 延迟组件（deferred components）入口，
# 引用 com.google.android.play.core.*（Play Core）。本项目不使用延迟组件，
# 也不引入 Play Core，缺失类仅影响未启用的代码路径，按 AGP 生成规则放行。
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
