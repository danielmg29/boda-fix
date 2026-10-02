// Boda Fix: the Flutter template's app build file, plus RELEASE SIGNING.
//
// A release APK must be signed with the same key forever: Android refuses an update signed
// with a different key. The key never enters the repository. It comes from:
//   * on your PC:   android/key.properties (written by tools/stage-03-release.ps1), or
//   * on GitHub:    environment variables set from encrypted repository secrets.
// With neither, release builds fall back to the debug key so `flutter run --release` works,
// and the CI workflow refuses to publish such a build.
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun secret(property: String, env: String): String? =
    keyProperties.getProperty(property) ?: System.getenv(env)?.takeIf { it.isNotBlank() }

val releaseStore = secret("storeFile", "BODA_KEYSTORE_PATH")

android {
    namespace = "dev.bodafix.boda_fix"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.bodafix.boda_fix"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseStore != null) {
            create("release") {
                storeFile = file(releaseStore)
                storePassword = secret("storePassword", "BODA_KEYSTORE_PASSWORD")
                keyAlias = secret("keyAlias", "BODA_KEY_ALIAS")
                keyPassword = secret("keyPassword", "BODA_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (releaseStore != null) signingConfigs.getByName("release")
                            else signingConfigs.getByName("debug")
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
