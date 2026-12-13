import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The server the app is built for (--dart-define=SERVER_URL=…). Flutter hands dart defines to
// Gradle as a comma-separated list of base64 values.
val serverUrl = (project.findProperty("dart-defines") as String?).orEmpty()
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .firstOrNull { it.startsWith("SERVER_URL=") }
    ?.substringAfter("=")
    .orEmpty()

android {
    namespace = "be.scouts99eme.admin"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "be.scouts99eme.admin"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Plain HTTP only for a build whose server is not https (a computer on the local network, development):
        // the qa and prod apps refuse it.
        manifestPlaceholders["usesCleartextTraffic"] = (!serverUrl.startsWith("https://")).toString()
    }

    // Two apps that can be installed side by side: qa (tested before promotion) and prod.
    // Build with `--flavor qa` or `--flavor prod`.
    buildFeatures {
        resValues = true // for the per-flavor app_name
    }
    flavorDimensions += "env"
    productFlavors {
        create("qa") {
            dimension = "env"
            applicationIdSuffix = ".qa"
            resValue("string", "app_name", "99e Admin QA")
        }
        create("prod") {
            dimension = "env"
            resValue("string", "app_name", "99e Admin")
        }
    }

    // The release key comes from the environment (CI secrets). Without it, release builds are
    // signed with the local debug key, so `flutter build apk --release` still works on any machine.
    val keystorePath = System.getenv("ANDROID_KEYSTORE_PATH")
    if (!keystorePath.isNullOrEmpty()) {
        signingConfigs {
            create("release") {
                storeFile = file(keystorePath)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
