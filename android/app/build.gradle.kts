plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.zodiac"
    // flutter_local_notifications 23 要求 compileSdk 37。
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications 依赖 java.time，需要开启核心库脱糖。
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.zodiac"
        // flutter_local_notifications 23 要求 minSdk >= 24。
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // Flutter Gradle 插件默认对 release 开启 R8（isMinifyEnabled）与
            // 资源压缩（isShrinkResources）。这里只补充本项目的 keep 规则：
            // google_mlkit_text_recognition 引用了未打包的韩文/日文/天城文选项类，
            // 缺少规则时 R8 会以 “Missing class” 中断 release 构建。
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // ML Kit 中文文字识别模型：google_mlkit_text_recognition 仅以 compileOnly
    // 声明该依赖，必须由宿主应用显式引入，否则中文识别会退化为拉丁文模型。
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
}
