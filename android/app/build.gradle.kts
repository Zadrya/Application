plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.zadrya.app"
    // flutter_local_notifications is built against API 37
    // (docs/adr/0055-notification-delivery.md). targetSdk stays below 37
    // (docs/adr/0006-device-family-and-orientation.md).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.zadrya.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Only the architectures that Flutter builds for. A package brings its
        // library for every one, and a device that finds just that library for
        // its own would take it, install the app and miss the engine
        // (docs/adr/0065-android-signed-release.md).
        providers.gradleProperty("target-platform").orNull?.let { platforms ->
            val abis =
                mapOf(
                    "android-arm" to "armeabi-v7a",
                    "android-arm64" to "arm64-v8a",
                    "android-x64" to "x86_64"
                )
            ndk.abiFilters.clear()
            ndk.abiFilters += platforms.split(",").map(abis::getValue)
        }
    }

    buildTypes {
        release {
            // Never the key of the owner: tool/release-apk.sh signs the file that
            // is shared again, after this build
            // (docs/adr/0065-android-signed-release.md).
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    // Unit tests on the JVM: what android.jar only declares does nothing.
    testOptions {
        unitTests {
            isReturnDefaultValues = true
            all {
                it.useTestNG()
                // The vectors of SurfaceContentTest: a change runs it again.
                it.inputs.file(
                    rootProject.file("../test/fixtures/surfaces/surface_content_file.json")
                )
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

dependencies {
    testImplementation("org.testng:testng:7.12.0")
}
