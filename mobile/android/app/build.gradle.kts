import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services") apply false
}

// Same identifier as the iOS bundle ID.
val appId = "com.familyboard.familyboardMobile"

// google-services.json is per-machine and gitignored (see docs/android-play-release.md).
// Without one registered for appId the app still builds and runs; only push is off.
val googleServicesFile = file("google-services.json")
if (googleServicesFile.exists() && googleServicesFile.readText().contains("\"$appId\"")) {
    apply(plugin = "com.google.gms.google-services")
} else {
    // quiet, not warn: the Flutter tool runs Gradle with -q and would hide a warning.
    logger.quiet(
        "WARNING: FamilyBoard: no google-services.json for $appId in android/app/ — " +
            "building without Firebase, push notifications are disabled.",
    )
}

// key.properties is gitignored and points at the operator's upload keystore.
// Without it, release builds fall back to the debug key so `flutter run --release`
// keeps working; such a bundle cannot be uploaded to Play.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.familyboard.familyboard_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = appId
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (keystorePropertiesFile.exists()) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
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
