import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// What the app is built with (--dart-define=SERVER_URL=…). Flutter hands dart defines to Gradle
// as a comma-separated list of base64 values.
val defines = (project.findProperty("dart-defines") as String?).orEmpty()
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .associate { it.substringBefore("=") to it.substringAfter("=") }

// The server the app is built for.
val serverUrl = defines["SERVER_URL"].orEmpty()

// The app in its Firebase project (« 1:<project number>:android:<hash> »), for the notifications;
// without it, the app has none.
val firebaseAppId = defines["FIREBASE_APP_ID"].orEmpty()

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
        // --target-platform only filters Flutter's own libraries: without this, the APK also carries
        // ML Kit's for 32-bit ARM and x86_64 (18 MB).
        if (project.findProperty("target-platform") == "android-arm64") {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
        }
        // Plain HTTP only for a build whose server is not https (a computer on the local network, development):
        // the qa and prod apps refuse it.
        manifestPlaceholders["usesCleartextTraffic"] = (!serverUrl.startsWith("https://")).toString()
        // What the google-services plugin would write from a google-services.json: Firebase starts
        // from these resources, also when a notification comes with the app closed.
        if (firebaseAppId.isNotEmpty()) {
            fun define(name: String) =
                defines[name]?.takeIf { it.isNotEmpty() } ?: error("--dart-define=$name is needed with FIREBASE_APP_ID")
            resValue("string", "google_app_id", firebaseAppId)
            resValue("string", "gcm_defaultSenderId", firebaseAppId.split(":")[1])
            resValue("string", "google_api_key", define("FIREBASE_API_KEY"))
            resValue("string", "project_id", define("FIREBASE_PROJECT_ID"))
        }
    }

    // Two apps that can be installed side by side: qa (tested before promotion) and prod.
    // Build with `--flavor qa` or `--flavor prod`.
    buildFeatures {
        resValues = true // for the per-flavor app_name, and Firebase's
    }
    flavorDimensions += "env"
    productFlavors {
        create("qa") {
            dimension = "env"
            applicationIdSuffix = ".qa"
            resValue("string", "app_name", "99e Admin Test")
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
