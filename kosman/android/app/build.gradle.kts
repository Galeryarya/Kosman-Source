plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val kosmanTestKeystore = rootProject.file("../signing/Kosman-Test-Signing.jks")

android {
    namespace = "id.kosman"
    compileSdk = 35
    ndkVersion = "27.0.12077973"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "id.kosman"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 29
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (kosmanTestKeystore.exists()) {
            create("kosmanTest") {
                storeFile = kosmanTestKeystore
                storePassword = "android"
                keyAlias = "kosman-test"
                keyPassword = "android"
            }
        }
    }

    buildTypes {
        release {
            // Dedicated test certificate. Production distribution needs its own signing configuration.
            signingConfig = signingConfigs.getByName(
                if (kosmanTestKeystore.exists()) "kosmanTest" else "debug"
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
