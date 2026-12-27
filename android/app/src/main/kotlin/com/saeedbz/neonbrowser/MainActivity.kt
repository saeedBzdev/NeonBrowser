package com.saeedbz.neonbrowser

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.pm.PackageManager
import android.os.Build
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
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FlutterFragmentActivity (not FlutterActivity): androidx BiometricPrompt
// needs a FragmentActivity host.
class MainActivity : FlutterFragmentActivity() {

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
                    HashMap(
                        prefs.all.filterKeys {
                            !it.startsWith("native_") && it != "dohCustomEnc"
                        }
                    )
                )
                "set" -> {
                    val key = call.argument<String>("key")
                    val value = call.argument<Any>("value")
                    if (key == null || value == null || key.startsWith("native_")) {
                        result.error("BAD_ARGS", "key/value required", null)
                    } else if (key == "dohCustom") {
                        // Feature 4: the custom DoH URL / token is stored
                        // Keystore-encrypted (dohCustomEnc), never in
                        // plaintext preferences. Fail-open: if encryption is
                        // unavailable the value is dropped and the preset
                        // provider (dohProvider) keeps being used.
                        val v = value.toString()
                        val enc = if (v.isEmpty()) null else Crypto.encrypt(v)
                        val editor = prefs.edit()
                        if (enc != null) editor.putString("dohCustomEnc", enc)
                        editor.remove("dohCustom").apply()
                        result.success(true)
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
                "setSecure" -> {
                    // Feature 3: FLAG_SECURE only while the active tab is
                    // private — recents / screenshots then show the neutral
                    // app cover instead of the page.
                    try {
                        val on = call.argument<Boolean>("on") == true
                        val w = window
                        if (on) {
                            w.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            w.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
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
        // Not only when finishing: if Android destroys the activity while
        // the process lives on (e.g. "Don't keep activities", low memory),
        // the tabs' WebViews and the channel would keep pointing at this
        // dead activity and the next MainActivity would reuse them.
        if (!isChangingConfigurations) Browser.detach()
        fileCallback?.onReceiveValue(null)
        fileCallback = null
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

    /** Returns false when the view could not be shown (caller must hide it). */
    fun showFullscreen(view: View, onExit: () -> Unit): Boolean {
        val decor = window.decorView as? FrameLayout ?: return false
        (view.parent as? ViewGroup)?.removeView(view)
        fullscreenView = view
        fullscreenExit = onExit
        decor.addView(
            view,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        // Real fullscreen for videos: hide the status and navigation bars.
        try {
            WindowCompat.getInsetsController(window, decor).apply {
                systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                hide(WindowInsetsCompat.Type.systemBars())
            }
        } catch (e: Exception) {
            Log.w("NeonMain", "hide system bars failed", e)
        }
        return true
    }

    fun hideFullscreen(view: View) {
        (view.parent as? ViewGroup)?.removeView(view)
        fullscreenView = null
        fullscreenExit = null
        try {
            WindowCompat.getInsetsController(window, window.decorView)
                .show(WindowInsetsCompat.Type.systemBars())
        } catch (e: Exception) {
            Log.w("NeonMain", "show system bars failed", e)
        }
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
     * Device authentication before a saved password is shown or copied:
     * fingerprint / face or the phone's PIN, pattern or password.
     * API 30+: androidx BiometricPrompt with BIOMETRIC_STRONG | DEVICE_CREDENTIAL.
     * Older: the KeyguardManager confirm-credential screen.
     * Replies "ok", "cancel", "fail" or "noLock".
     */
    fun deviceAuth(title: String, result: MethodChannel.Result) {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) {
            result.success("noLock")
            return
        }
        authResult?.success("cancel")
        authResult = result
        val heading = title.ifEmpty { "NeonBrowser" }
        try {
            val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
            if (Build.VERSION.SDK_INT >= 30 &&
                BiometricManager.from(this).canAuthenticate(authenticators) ==
                BiometricManager.BIOMETRIC_SUCCESS
            ) {
                val prompt = BiometricPrompt(
                    this, ContextCompat.getMainExecutor(this),
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) =
                            replyAuth("ok")

                        override fun onAuthenticationError(code: Int, msg: CharSequence) =
                            replyAuth(
                                when (code) {
                                    BiometricPrompt.ERROR_USER_CANCELED,
                                    BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                                    BiometricPrompt.ERROR_CANCELED -> "cancel"
                                    BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL -> "noLock"
                                    else -> "fail"
                                }
                            )
                        // onAuthenticationFailed (one wrong finger) is not
                        // final: the prompt stays open for another try.
                    }
                )
                prompt.authenticate(
                    BiometricPrompt.PromptInfo.Builder()
                        .setTitle(heading)
                        .setAllowedAuthenticators(authenticators)
                        .build()
                )
            } else {
                @Suppress("DEPRECATION")
                val intent = km.createConfirmDeviceCredentialIntent(heading, null)
                if (intent == null) {
                    replyAuth("noLock")
                } else {
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, REQUEST_AUTH)
                }
            }
        } catch (e: Exception) {
            replyAuth("fail")
        }
    }

    private fun replyAuth(status: String) {
        val r = authResult ?: return
        authResult = null
        if (status == "ok") Passwords.markAuthenticated()
        r.success(status)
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
            REQUEST_AUTH -> replyAuth(if (resultCode == Activity.RESULT_OK) "ok" else "cancel")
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
