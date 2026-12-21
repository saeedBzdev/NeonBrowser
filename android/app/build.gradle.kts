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

    // Fixed release key from CI secrets (decoded to app/neon.jks). Release
    // builds FAIL when the keystore or its env vars are missing: an APK signed
    // with a throwaway debug key cannot update installs signed with the real key.
    val ksFile = file("neon.jks")
    val ksPass = System.getenv("KEYSTORE_PASSWORD")
    val hasRelease = ksFile.exists() && !ksPass.isNullOrEmpty()
    signingConfigs {
        if (hasRelease) {
            create("release") {
                storeFile = ksFile
                storePassword = ksPass
                storeType = "pkcs12"
                keyAlias = System.getenv("KEY_ALIAS") ?: "neon"
                keyPassword = System.getenv("KEY_PASSWORD") ?: ksPass
            }
        }
    }

    buildTypes {
        release {
            if (hasRelease) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                val wantsRelease = gradle.startParameter.taskNames.any {
                    it.contains("Release", ignoreCase = true)
                }
                if (wantsRelease) {
                    throw GradleException(
                        "Release signing key missing: android/app/neon.jks and " +
                        "KEYSTORE_PASSWORD (plus KEY_ALIAS/KEY_PASSWORD) are required. " +
                        "Refusing to sign a release with the debug key."
                    )
                }
                signingConfig = null
            }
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
    // Device auth (fingerprint / face / screen lock) before a saved password
    // is shown or copied; needs MainActivity to be a FragmentActivity.
    implementation("androidx.biometric:biometric:1.1.0")
    // @OptIn for the experimental androidx.webkit preconnect / prefetch APIs.
    implementation("androidx.annotation:annotation-experimental:1.4.1")
    // DNS over HTTPS resolver for the in-app DoH proxy (DohProxy.kt).
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.squareup.okhttp3:okhttp-dnsoverhttps:4.12.0")
}
