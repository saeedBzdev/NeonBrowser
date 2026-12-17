plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.saeedbz.neonbrowser"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.saeedbz.neonbrowser"
        // 24: WebView scroll listener, DownloadManager public dirs, VpnService
        // disallowed apps; androidx.webkit features are checked at runtime.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Demo signing with the debug key so `flutter build apk --release`
            // works out of the box. Replace with Saeed's own keystore for a
            // real release.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Modern WebView APIs (profiles for private tabs, document-start
    // scripts, algorithmic darkening) on top of the system WebView.
    implementation("androidx.webkit:webkit:1.18.0")
    // NotificationCompat / ServiceCompat / FileProvider for the downloader.
    implementation("androidx.core:core-ktx:1.13.1")
    // @OptIn for the experimental androidx.webkit preconnect / prefetch APIs.
    implementation("androidx.annotation:annotation-experimental:1.4.1")
    // DNS over HTTPS resolver for the in-app DoH proxy (DohProxy.kt).
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.squareup.okhttp3:okhttp-dnsoverhttps:4.12.0")
}
