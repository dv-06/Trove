plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.trove.trove"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.trove.trove"
        // 24 is the floor for the camera and SQLite plugins used here.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // The lab deliverable is a debug APK; release stays on the debug
            // keystore so `flutter build apk --release` also works out of the box.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // FileProvider, used to hand stored PDFs to other apps as content:// URIs.
    implementation("androidx.core:core-ktx:1.13.1")
}

flutter {
    source = "../.."
}
