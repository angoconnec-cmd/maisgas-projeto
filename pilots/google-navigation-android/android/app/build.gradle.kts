plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val navigationKey = providers.environmentVariable("MAISGAS_PILOT_NAV_KEY").orElse("").get()
require(navigationKey.isEmpty() || navigationKey.matches(Regex("AIza[A-Za-z0-9_-]{35}"))) {
    "Provide a valid restricted Google Android API key or leave the pilot disabled."
}

// Ship the unmodified third-party notices from the same AAR as the Flutter plugin.
val navNotices by configurations.creating {
    isTransitive = false
    isCanBeConsumed = false
}
val googleAssets = layout.buildDirectory.dir("generated/pilotNavAssets")
val extractGoogleNotices = tasks.register<Sync>("extractGoogleNotices") {
    from({ zipTree(navNotices.singleFile) }) {
        include("NOTICE.txt", "LICENSE")
        rename("^LICENSE$", "LICENSES.txt")
    }
    into(googleAssets.map { it.dir("google_navigation") })
    doLast {
        for (filename in listOf("NOTICE.txt", "LICENSES.txt")) {
            require(googleAssets.get().file("google_navigation/" + filename).asFile.length() > 0) {
                "The pinned Google Navigation AAR is missing a required legal notice."
            }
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
    sourceSets.getByName("main").assets.srcDir(googleAssets.get().asFile)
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

tasks.named("preBuild").configure { dependsOn(extractGoogleNotices) }
tasks.matching { it.name.matches(Regex("merge.*Assets")) }.configureEach {
    dependsOn(extractGoogleNotices)
}

dependencies {
    add(navNotices.name, "com.google.android.libraries.navigation:navigation:8.1.0@aar")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
}

flutter {
    source = "../.."
}
