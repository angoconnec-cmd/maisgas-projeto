plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val navigationKey = providers.environmentVariable("MAISGAS_PILOT_NAV_KEY").orElse("").get()
require(navigationKey.isEmpty() || navigationKey.matches(Regex("AIza[A-Za-z0-9_-]{35}"))) {
    "Provide a valid restricted Google Android API key or leave the pilot disabled."
}

if (navigationKey.isNotEmpty()) {
    for (notice in listOf("NOTICE.txt", "LICENSES.txt")) {
        require(file("src/main/assets/google_navigation/" + notice).let { it.isFile && it.length() > 0 }) {
            "Install the official Navigation SDK 8.1.0 notice and license files before enabling the pilot."
        }
    }
}

android {
    namespace = "ao.maisgas.mais_gas.navpilot"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ao.maisgas.mais_gas.navpilot"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        manifestPlaceholders["googleNavigationKey"] = navigationKey
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
}

flutter {
    source = "../.."
}
