import java.util.Properties

plugins {
    id("com.android.application")
    // After the Android and Kotlin plugins, as Flutter asks.
    id("dev.flutter.flutter-gradle-plugin")
}

// What a release is signed with: `android/key.properties` says where the key is,
// and is never in the repository. Without it a build has this computer's debug
// key, and isn't one to give out (grondwet B12).
val key = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "io.github.jakobjava.wereldlijn"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.jakobjava.wereldlijn"
        // Android 11 (grondwet B12).
        minSdk = maxOf(30, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (!key.isEmpty) {
            create("release") {
                storeFile = file(key.getProperty("storeFile"))
                storePassword = key.getProperty("storePassword")
                keyAlias = key.getProperty("keyAlias")
                keyPassword = key.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}

dependencies {
    // Runs the tests of what decides in the tracker; no part of the app.
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}
