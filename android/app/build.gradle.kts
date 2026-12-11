import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val storeRelease = providers.gradleProperty("moneyStoreRelease").orNull == "true"
val storeKeys = Properties()
if (storeRelease) {
    val keysFile = rootProject.file("key.properties")
    require(keysFile.isFile) { "A store release requires android/key.properties." }
    keysFile.inputStream().use { storeKeys.load(it) }
    for (key in listOf("storeFile", "storePassword", "keyAlias", "keyPassword")) {
        require(!storeKeys.getProperty(key).isNullOrBlank()) { "Missing $key in android/key.properties." }
    }
}

android {
    namespace = "app.wheresmymoney.wheres_my_money"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.wheresmymoney.personal"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (storeRelease) {
            create("production") {
                storeFile = rootProject.file(storeKeys.getProperty("storeFile"))
                storePassword = storeKeys.getProperty("storePassword")
                keyAlias = storeKeys.getProperty("keyAlias")
                keyPassword = storeKeys.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Personal sideloads can use the local debug key.
            signingConfig = signingConfigs.getByName(if (storeRelease) "production" else "debug")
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
