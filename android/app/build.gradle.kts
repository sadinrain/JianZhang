import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingDir = providers.environmentVariable("JIANZHANG_SIGNING_DIR")
    .orElse(System.getProperty("user.home") + "/.android/jianzhang").get()
val releaseStore = file("$signingDir/jianzhang-release.jks")
val passwordFile = file("$signingDir/release-password.txt")
val releasePassword = passwordFile.takeIf { it.isFile }?.readText()?.trim()
val releaseAlias = "jianzhang"

val checkReleaseCertificate = tasks.register("checkReleaseCertificate") {
    val store = releaseStore
    val secret = passwordFile
    val alias = releaseAlias
    doLast {
        check(store.isFile && secret.isFile) { "缺少简账正式签名文件，请参阅 README.md" }
        val keys = KeyStore.getInstance("JKS")
        store.inputStream().use { keys.load(it, secret.readText().trim().toCharArray()) }
        check(keys.isKeyEntry(alias)) { "缺少简账签名私钥" }
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(keys.getCertificate(alias).encoded)
            .joinToString("") { "%02x".format(it) }
        check(digest == "1cddcef688e6fae4378eeed0e387dd735426030f38920b9378f3c0d8ee1ebb0b") {
            "简账正式签名证书不匹配，已停止构建"
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(checkReleaseCertificate)
}

android {
    namespace = "com.jianzhang.ledger"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.jianzhang.ledger"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        // Match plugin libraries to the engine for single-ABI ARM64 builds.
        if (project.findProperty("target-platform") == "android-arm64" &&
            project.findProperty("split-per-abi") != "true") {
            ndk {
                abiFilters.clear()
                abiFilters.add("arm64-v8a")
            }
        }
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStore
            storeType = "JKS"
            storePassword = releasePassword
            keyAlias = releaseAlias
            keyPassword = releasePassword
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            proguardFiles("ocr-rules.pro")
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

dependencies {
    implementation("cz.adaptech.tesseract4android:tesseract4android:4.9.0")
}
