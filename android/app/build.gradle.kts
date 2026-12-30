import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = releaseKeystorePropertiesFile.isFile
val releaseKeystoreProperties = Properties()
if (hasReleaseSigning) {
    FileInputStream(releaseKeystorePropertiesFile).use { releaseKeystoreProperties.load(it) }
}

fun requiredSigningProperty(name: String): String =
    releaseKeystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException(
            "Android release signing: '$name' is missing in ${releaseKeystorePropertiesFile.path}. " +
                "See android/key.properties.example and docs/ANDROID_RELEASE_SIGNING.md.",
        )

android {
    namespace = "io.github.hailingudhhd.countdown_days"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Stable reverse-DNS identifier derived from the repository owner.
        // Keep in sync with iOS/macOS/linux/Windows project identifiers.
        applicationId = "io.github.hailingudhhd.countdown_days"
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

    packaging {
        jniLibs {
            // Android preview/deadline audio uses the framework MediaPlayer.
            // Do not package the archived libmpv recovery copy into the APK;
            // desktop targets still receive their normal media_kit runtimes.
            excludes += setOf(
                "**/libmpv.so",
                "**/libmediakitandroidhelper.so",
            )
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = rootProject.file(requiredSigningProperty("storeFile"))
                storePassword = requiredSigningProperty("storePassword")
                keyAlias = requiredSigningProperty("keyAlias")
                keyPassword = requiredSigningProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Production builds use android/key.properties (gitignored). CI without a keystore
            // falls back to debug signing so L1 build checks still run; such artifacts are not
            // production-signed release packages.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "Android release signing: android/key.properties not found; falling back to debug signing. " +
                        "This build is NOT a production-signed release.",
                )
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

dependencies {
    // Wearable Data Layer bridge for the standalone Wear OS companion app.
    implementation("com.google.android.gms:play-services-wearable:18.2.0")
}

flutter {
    // This optional alias is only for native compiler path compatibility.
    // It references the existing project; no source is copied or rewritten.
    source = providers.environmentVariable("COUNTDOWN_FLUTTER_SOURCE").orNull ?: "../.."
}
