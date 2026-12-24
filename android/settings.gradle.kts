pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            // Flutter 写入 UTF-8 路径，Java Properties 字节流按 Latin-1 读取。
            // 重存为 Java 转义格式，让 Flutter 插件加载器和 AGP 正确读取中文路径。
            val localProperties = file("local.properties")
            localProperties.reader(Charsets.UTF_8).use { properties.load(it) }
            localProperties.outputStream().use { properties.store(it, null) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
