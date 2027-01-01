plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.buildwithoracle.ocnext.flutter"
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
        applicationId = "com.buildwithoracle.ocnext.flutter"
        // 24 with this Flutter, which is also what flutter_secure_storage needs (mobile_scanner: 23)
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // The key of the published app comes from outside (release.yml). Without it a build is signed for trying only, and can never take the
    // place of a published one on a phone
    val store = System.getenv("ANDROID_KEYSTORE")
    if (store != null) {
        signingConfigs.create("published") {
            storeFile = file(store)
            storeType = "PKCS12"
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias = "oracle-one"
            keyPassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (store != null) "published" else "debug")
        }
    }
}

flutter {
    source = "../.."
}
