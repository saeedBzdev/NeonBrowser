package com.saeedbz.neonbrowser

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.app.SearchManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    companion object {
        private const val REQUEST_FILE_CHOOSER = 7101
        private const val REQUEST_VPN = 7102
        private const val REQUEST_WALLPAPER = 7103
        private const val REQUEST_AUTH = 7104
        private const val REQUEST_NOTIFY = 7105
    }

    private var fileCallback: ValueCallback<Array<Uri>>? = null
    private var vpnResult: MethodChannel.Result? = null
    private var wallpaperResult: MethodChannel.Result? = null
    private var initialUrl: String? = null
    private var authResult: MethodChannel.Result? = null

    var fullscreenView: View? = null
        private set
    private var fullscreenExit: (() -> Unit)? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialUrl = urlFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        urlFromIntent(intent)?.let { Browser.emit("openUrl", -1, mapOf("url" to it)) }
    }

    fun takeInitialUrl(): String? {
        val u = initialUrl
        initialUrl = null
        return u
    }

    private fun urlFromIntent(intent: Intent?): String? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.dataString
            Intent.ACTION_WEB_SEARCH -> intent.getStringExtra(SearchManager.QUERY)
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            else -> null
        }?.takeIf { it.isNotBlank() }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val prefs = getSharedPreferences(BrowserConfig.PREFS, Context.MODE_PRIVATE)

        Browser.attach(this, messenger, prefs)
        flutterEngine.platformViewsController.registry
            .registerViewFactory(Browser.VIEW_TYPE, NeonWebViewFactory(this))

        MethodChannel(messenger, "neon_browser/settings").setMethodCallHandler { call, result ->
            when (call.method) {
                "getAll" -> result.success(
                    HashMap(prefs.all.filterKeys { !it.startsWith("native_") })
                )
                "set" -> {
                    val key = call.argument<String>("key")
                    val value = call.argument<Any>("value")
                    if (key == null || value == null || key.startsWith("native_")) {
                        result.error("BAD_ARGS", "key/value required", null)
                    } else {
                        val editor = prefs.edit()
                        when (value) {
                            is Boolean -> editor.putBoolean(key, value)
                            is Int -> editor.putInt(key, value)
                            is Long -> editor.putLong(key, value)
                            is Double -> editor.putFloat(key, value.toFloat())
                            is Float -> editor.putFloat(key, value)
                            is String -> editor.putString(key, value)
                            else -> editor.putString(key, value.toString())
                        }
                        editor.apply()
                        result.success(true)
                    }
                }
                "pickWallpaper" -> pickWallpaper(result)
                "appInfo" -> {
                    val info = try {
                        packageManager.getPackageInfo(packageName, 0)
                    } catch (e: Exception) {
                        null
                    }
                    @Suppress("DEPRECATION")
                    result.success(
                        mapOf(
                            "versionName" to (info?.versionName ?: ""),
                            "versionCode" to (info?.versionCode ?: 0),
                            "engine" to WebViewInfo.version(this)
                        )
                    )
                }
                else -> result.notImplemented()
            }
        }

        // App Tracking Protection survives app restarts while switched on.
        if (prefs.getBoolean("appTrackingProtection", false) && VpnService.prepare(this) == null) {
            TrackerVpnService.start(this)
        }
    }

    override fun onDestroy() {
        if (isFinishing) Browser.detach()
        super.onDestroy()
    }

    // ---- Web page helpers ----

    fun openFileChooser(
        callback: ValueCallback<Array<Uri>>,
        params: WebChromeClient.FileChooserParams
    ): Boolean {
        fileCallback?.onReceiveValue(null)
        fileCallback = callback
        return try {
            @Suppress("DEPRECATION")
            startActivityForResult(params.createIntent(), REQUEST_FILE_CHOOSER)
            true
        } catch (e: Exception) {
            fileCallback = null
            false
        }
    }

    fun showFullscreen(view: View, onExit: () -> Unit) {
        val decor = window.decorView as? FrameLayout ?: return
        fullscreenView = view
        fullscreenExit = onExit
        decor.addView(
            view,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
    }

    fun hideFullscreen(view: View) {
        (view.parent as? ViewGroup)?.removeView(view)
        fullscreenView = null
        fullscreenExit = null
    }

    /** Android 13+: the download progress notification needs this. */
    fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            try {
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFY)
            } catch (e: Exception) {
                // ignore
            }
        }
    }

    /**
     * Device authentication before a saved password is shown: biometrics
     * or the screen lock. Replies "ok", "fail" or "noLock".
     */
    fun deviceAuth(title: String, result: MethodChannel.Result) {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) {
            result.success("noLock")
            return
        }
        authResult?.success("fail")
        authResult = result
        fun reply(ok: Boolean) {
            val r = authResult ?: return
            authResult = null
            if (ok) Passwords.markAuthenticated()
            r.success(if (ok) "ok" else "fail")
        }
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                val builder = BiometricPrompt.Builder(this).setTitle(title.ifEmpty { "NeonBrowser" })
                if (Build.VERSION.SDK_INT >= 30) {
                    builder.setAllowedAuthenticators(
                        BiometricManager.Authenticators.BIOMETRIC_WEAK or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                } else {
                    @Suppress("DEPRECATION")
                    builder.setDeviceCredentialAllowed(true)
                }
                builder.build().authenticate(
                    CancellationSignal(), mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) = reply(true)
                        override fun onAuthenticationError(code: Int, msg: CharSequence?) = reply(false)
                    }
                )
            } else {
                @Suppress("DEPRECATION")
                val intent = km.createConfirmDeviceCredentialIntent(title, null)
                if (intent == null) {
                    reply(true)
                } else {
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQUEST_AUTH)
                }
            }
        } catch (e: Exception) {
            reply(false)
        }
    }

    fun startTrackerVpn(result: MethodChannel.Result) {
        val prepare = try {
            VpnService.prepare(this)
        } catch (e: Exception) {
            null
        }
        if (prepare == null) {
            TrackerVpnService.start(this)
            result.success(true)
            return
        }
        vpnResult?.success(false)
        vpnResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(prepare, REQUEST_VPN)
        } catch (e: Exception) {
            vpnResult = null
            result.success(false)
        }
    }

    private fun pickWallpaper(result: MethodChannel.Result) {
        wallpaperResult?.success(null)
        wallpaperResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_WALLPAPER)
        } catch (e: Exception) {
            wallpaperResult = null
            result.success(null)
        }
    }

    private fun copyWallpaper(uri: Uri): String? {
        return try {
            val dir = File(filesDir, "wallpapers")
            if (!dir.exists()) dir.mkdirs()
            dir.listFiles()?.forEach { it.delete() }
            val dest = File(dir, "wallpaper_${System.currentTimeMillis()}.img")
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { stream -> dest.outputStream().use { out -> stream.copyTo(out) } }
            dest.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            REQUEST_FILE_CHOOSER -> {
                val cb = fileCallback
                fileCallback = null
                cb?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(resultCode, data))
            }
            REQUEST_AUTH -> {
                val r = authResult
                authResult = null
                val ok = resultCode == Activity.RESULT_OK
                if (ok) Passwords.markAuthenticated()
                r?.success(if (ok) "ok" else "fail")
            }
            REQUEST_VPN -> {
                val ok = resultCode == Activity.RESULT_OK
                if (ok) TrackerVpnService.start(this)
                vpnResult?.success(ok)
                vpnResult = null
            }
            REQUEST_WALLPAPER -> {
                val r = wallpaperResult
                wallpaperResult = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    r?.success(null)
                } else {
                    Thread {
                        val path = copyWallpaper(uri)
                        runOnUiThread { r?.success(path) }
                    }.start()
                }
            }
            else -> {
                @Suppress("DEPRECATION")
                super.onActivityResult(requestCode, resultCode, data)
            }
        }
    }
}
