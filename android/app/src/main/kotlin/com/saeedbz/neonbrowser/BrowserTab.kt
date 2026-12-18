package com.saeedbz.neonbrowser

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.net.http.SslError
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.JavascriptInterface
import android.webkit.PermissionRequest
import android.webkit.SslErrorHandler
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.ScriptHandler
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/**
 * One browser tab: a native Chromium WebView (Android System WebView) that
 * lives as long as the tab, independent of the Flutter platform view that
 * shows it. Switching tabs only re-parents the WebView.
 */
@SuppressLint("SetJavaScriptEnabled")
class BrowserTab(
    val id: Int,
    val incognito: Boolean,
    private val activity: MainActivity,
    desktopInitial: Boolean
) {
    val webView: WebView
    var desktop = desktopInitial
        private set

    /** The platform view currently showing this tab (see NeonWebViewFactory). */
    var ownerViewId = -1

    @Volatile private var pageHost = ""
    @Volatile private var blockedCount = 0
    @Volatile private var blockedEmitScheduled = false

    /** http:// URL we upgraded to https://, kept until the https load works. */
    private var pendingHttpFallback: String? = null

    private var fingerprintScript: ScriptHandler? = null
    private var scrollAcc = 0f
    private var lastScrollEmit = 0L
    private val density: Float
    private val main = Handler(Looper.getMainLooper())
    private val chrome = Chrome()

    init {
        val theme = if (BrowserConfig.webDark) R.style.WebDark else R.style.WebLight
        webView = (if (incognito) null else Speed.takeSpare(activity, BrowserConfig.webDark))
            ?: WebView(ContextThemeWrapper(activity, theme))
        density = activity.resources.displayMetrics.density
        if (incognito && Browser.privateProfilesSupported) {
            // Must happen before anything else touches this WebView.
            try {
                WebViewCompat.setProfile(webView, Browser.INCOGNITO_PROFILE)
            } catch (e: Exception) {
                // Falls back to the shared profile with no-cache mode.
            }
        }
        configure()
    }

    val cookieManager: CookieManager?
        get() = if (incognito) Browser.incognitoCookies() else CookieManager.getInstance()

    private fun configure() {
        val s = webView.settings
        s.javaScriptEnabled = BrowserConfig.javascript
        s.domStorageEnabled = true
        s.setSupportZoom(true)
        s.builtInZoomControls = true
        s.displayZoomControls = false
        s.loadWithOverviewMode = true
        s.useWideViewPort = true
        s.mediaPlaybackRequiresUserGesture = true
        s.setSupportMultipleWindows(false)
        s.javaScriptCanOpenWindowsAutomatically = false
        s.allowFileAccess = false
        s.allowContentAccess = false
        s.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        s.setGeolocationEnabled(false)
        s.cacheMode = if (incognito) WebSettings.LOAD_NO_CACHE else WebSettings.LOAD_DEFAULT
        applyUserAgent()
        applyDarkening()
        try {
            CookieManager.getInstance()
                .setAcceptThirdPartyCookies(webView, !BrowserConfig.blockThirdPartyCookies)
        } catch (e: Exception) {
            // ignore
        }
        webView.isVerticalScrollBarEnabled = true
        webView.isHorizontalScrollBarEnabled = false
        webView.webViewClient = Client()
        webView.webChromeClient = chrome
        webView.setDownloadListener { url, userAgent, contentDisposition, mimeType, _ ->
            activity.askNotificationPermission()
            val name = Downloads.start(activity, url, userAgent, contentDisposition, mimeType, cookieManager, incognito)
            if (name != null) {
                Browser.emit("download", id, mapOf("name" to name))
            } else {
                Browser.emit("downloadFailed", id, mapOf("url" to url))
            }
        }
        webView.setOnScrollChangeListener { _, _, y, _, oldY -> onScroll(y, y - oldY) }
        webView.setOnLongClickListener { onLongPress() }
        webView.setFindListener { active, total, done ->
            if (done) Browser.emit("find", id, mapOf("active" to active, "total" to total))
        }
        applyAntiFingerprint()
        webView.addJavascriptInterface(PwBridge(), "__neonPw")
    }

    // ---- Passwords (see Passwords.kt / Scripts.PASSWORD_WATCH) ----

    /** Captured on submit; kept in memory only until offered. */
    private var pendingCred: Triple<String, String, String>? = null
    /** Offered to the user, waiting for "Save". */
    private var offeredCred: Triple<String, String, String>? = null
    private var filledThisPage = false
    private val offerLater = Runnable { offerPending() }

    private inner class PwBridge {
        @JavascriptInterface
        fun submit(user: String?, pass: String?) {
            val u = user ?: ""
            val p = pass ?: ""
            if (p.isEmpty() || p.length > 512 || u.length > 512) return
            main.post {
                val url = webView.url ?: return@post
                if (!url.startsWith("http")) return@post
                pendingCred = Triple(url, u, p)
                main.removeCallbacks(offerLater)
                main.postDelayed(offerLater, 3500)
            }
        }

        @JavascriptInterface
        fun ready() {
            main.post { autofill() }
        }
    }

    private fun offerPending() {
        main.removeCallbacks(offerLater)
        val cred = pendingCred ?: return
        pendingCred = null
        if (incognito || !BrowserConfig.passwords) return
        val st = Passwords.status(activity, cred.first, cred.second, cred.third)
        if (st < 0) return
        offeredCred = cred
        Browser.emit(
            "pwOffer", id,
            mapOf("site" to Passwords.siteOf(cred.first), "username" to cred.second, "update" to (st == 1))
        )
    }

    fun saveOffered(): Boolean {
        val cred = offeredCred ?: return false
        offeredCred = null
        Passwords.save(activity, cred.first, cred.second, cred.third)
        return true
    }

    fun dismissOffered() {
        offeredCred = null
    }

    private fun autofill() {
        if (filledThisPage || !BrowserConfig.passwords) return
        val url = webView.url ?: return
        val entries = Passwords.forUrl(activity, url)
        if (entries.isEmpty()) return
        filledThisPage = true
        if (entries.size == 1) {
            fill(entries[0].id)
        } else {
            Browser.emit(
                "pwChoose", id,
                mapOf(
                    "site" to Passwords.siteOf(url),
                    "accounts" to entries.map { mapOf("id" to it.id, "username" to it.username) }
                )
            )
        }
    }

    fun fill(credId: Long): Boolean {
        val url = webView.url ?: return false
        val e = Passwords.forUrl(activity, url).firstOrNull { it.id == credId } ?: return false
        webView.evaluateJavascript(
            Scripts.passwordFill(org.json.JSONObject.quote(e.username), org.json.JSONObject.quote(e.password)),
            null
        )
        return true
    }

    /** Re-applies settings after the user changed them in Settings. */
    fun applySettings() {
        webView.settings.javaScriptEnabled = BrowserConfig.javascript
        applyUserAgent()
        applyDarkening()
        try {
            CookieManager.getInstance()
                .setAcceptThirdPartyCookies(webView, !BrowserConfig.blockThirdPartyCookies)
        } catch (e: Exception) {
            // ignore
        }
        applyAntiFingerprint()
    }

    private fun applyUserAgent() {
        val base = try {
            WebSettings.getDefaultUserAgent(activity)
        } catch (e: Exception) {
            webView.settings.userAgentString ?: ""
        }
        val major = Regex("Chrome/(\\d+)").find(base)?.groupValues?.getOrNull(1) ?: "130"
        val ua = when {
            desktop ->
                "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) " +
                    "Chrome/$major.0.0.0 Safari/537.36"
            BrowserConfig.antiFingerprint ->
                "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) " +
                    "Chrome/$major.0.0.0 Mobile Safari/537.36"
            // Plain Chrome UA: without "; wv" sites treat us as a browser.
            else -> base.replace("; wv", "").replace(Regex("Version/\\d+(\\.\\d+)* "), "")
        }
        webView.settings.userAgentString = ua
    }

    private fun applyDarkening() {
        if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) {
            try {
                WebSettingsCompat.setAlgorithmicDarkeningAllowed(webView.settings, BrowserConfig.webDark)
            } catch (e: Exception) {
                // ignore
            }
        }
    }

    private fun applyAntiFingerprint() {
        try {
            fingerprintScript?.remove()
        } catch (e: Exception) {
            // ignore
        }
        fingerprintScript = null
        if (BrowserConfig.antiFingerprint &&
            WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
        ) {
            try {
                fingerprintScript = WebViewCompat.addDocumentStartJavaScript(
                    webView, Scripts.ANTI_FINGERPRINT, setOf("*")
                )
            } catch (e: Exception) {
                fingerprintScript = null
            }
        }
    }

    // ---- Commands ----

    fun load(raw: String) {
        if (!incognito) {
            // Offline: show cached copies instead of an error page.
            webView.settings.cacheMode = if (Speed.online(activity)) {
                WebSettings.LOAD_DEFAULT
            } else {
                WebSettings.LOAD_CACHE_ELSE_NETWORK
            }
        }
        val uri = Uri.parse(raw)
        if (uri.scheme == "http" && shouldUpgrade(uri)) {
            pendingHttpFallback = raw
            webView.loadUrl(uri.buildUpon().scheme("https").build().toString())
        } else {
            pendingHttpFallback = null
            webView.loadUrl(raw)
        }
    }

    fun loadInsecure(raw: String) {
        Uri.parse(raw).host?.let { Browser.httpExceptions.add(it.lowercase()) }
        pendingHttpFallback = null
        webView.loadUrl(raw)
    }

    fun setDesktop(on: Boolean) {
        if (desktop == on) return
        desktop = on
        applyUserAgent()
        webView.reload()
    }

    fun state(): Map<String, Any?> = mapOf(
        "url" to (webView.url ?: ""),
        "title" to (webView.title ?: ""),
        "canBack" to webView.canGoBack(),
        "canForward" to webView.canGoForward(),
        "progress" to webView.progress,
        "blocked" to blockedCount,
        "desktop" to desktop
    )

    fun snapshot(): ByteArray? {
        val w = webView.width
        val h = webView.height
        if (w <= 0 || h <= 0) return null
        return try {
            val scale = 0.4f
            val bmp = Bitmap.createBitmap(
                (w * scale).toInt().coerceAtLeast(1),
                (h * scale).toInt().coerceAtLeast(1),
                Bitmap.Config.ARGB_8888
            )
            val canvas = Canvas(bmp)
            canvas.scale(scale, scale)
            canvas.translate(-webView.scrollX.toFloat(), -webView.scrollY.toFloat())
            webView.draw(canvas)
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.JPEG, 72, out)
            bmp.recycle()
            out.toByteArray()
        } catch (e: Throwable) {
            null
        }
    }

    fun detach() {
        (webView.parent as? ViewGroup)?.removeView(webView)
    }

    fun destroy() {
        detach()
        try {
            webView.stopLoading()
            webView.webChromeClient = null
            webView.destroy()
        } catch (e: Exception) {
            // ignore
        }
    }

    // ---- Internals ----

    private fun shouldUpgrade(uri: Uri): Boolean {
        if (!BrowserConfig.httpsOnly) return false
        val host = uri.host?.lowercase() ?: return false
        if (Browser.httpExceptions.contains(host)) return false
        if (host == "localhost" || host.endsWith(".local") || host.endsWith(".localhost")) return false
        // IP literals and single-label intranet names rarely have certificates.
        if (!host.contains('.') || host.matches(Regex("^[0-9.]+$")) || host.contains(':')) return false
        return true
    }

    /// Tells Flutter whether the page fits without scrolling, so short
    /// pages (router panels etc.) are shown below the bar, not under it.
    private fun checkFits(view: WebView) {
        if (!BrowserConfig.javascript) return
        view.evaluateJavascript(Scripts.FITS_CHECK) { value ->
            Browser.emit("fits", id, mapOf("fits" to (value == "true")))
        }
    }

    private fun onScroll(y: Int, dy: Int) {
        scrollAcc += dy / density
        val now = SystemClock.uptimeMillis()
        if (now - lastScrollEmit >= 48 || y == 0) {
            lastScrollEmit = now
            val d = scrollAcc
            scrollAcc = 0f
            Browser.emit("scroll", id, mapOf("y" to (y / density).toDouble(), "dy" to d.toDouble()))
        }
    }

    private fun onLongPress(): Boolean {
        val hit = webView.hitTestResult
        val type = hit.type
        if (type != WebView.HitTestResult.SRC_ANCHOR_TYPE &&
            type != WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE &&
            type != WebView.HitTestResult.IMAGE_TYPE
        ) return false
        var link: String? = null
        var image: String? = null
        when (type) {
            WebView.HitTestResult.SRC_ANCHOR_TYPE -> link = hit.extra
            WebView.HitTestResult.IMAGE_TYPE -> image = hit.extra
            else -> {
                image = hit.extra
                val msg: Message = main.obtainMessage()
                webView.requestFocusNodeHref(msg)
                link = msg.data?.getString("url")
            }
        }
        Browser.emit("longPress", id, mapOf("link" to link, "image" to image))
        return true
    }

    private fun scheduleBlockedEmit() {
        if (blockedEmitScheduled) return
        blockedEmitScheduled = true
        main.postDelayed({
            blockedEmitScheduled = false
            Browser.emit("blocked", id, mapOf("count" to blockedCount))
        }, 250)
    }

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val uri = request.url
            val scheme = uri.scheme?.lowercase() ?: return false
            when (scheme) {
                "http", "https" -> {
                    if (request.isForMainFrame && scheme == "http" && shouldUpgrade(uri)) {
                        pendingHttpFallback = uri.toString()
                        view.loadUrl(uri.buildUpon().scheme("https").build().toString())
                        return true
                    }
                    return false
                }
                "about", "data", "blob", "javascript" -> return false
                else -> {
                    if (request.hasGesture() || request.isForMainFrame) {
                        Browser.openExternal(activity, this@BrowserTab, uri.toString())
                    }
                    return true
                }
            }
        }

        override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
            offerPending()
            filledThisPage = false
            Uri.parse(url ?: "").host?.let { pageHost = it.lowercase() }
            if (BrowserConfig.antiFingerprint &&
                !WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
            ) {
                view.evaluateJavascript(Scripts.ANTI_FINGERPRINT, null)
            }
            Browser.emit("started", id, state() + mapOf("url" to (url ?: "")))
        }

        override fun onPageFinished(view: WebView, url: String?) {
            pendingHttpFallback = null
            if (BrowserConfig.passwords && BrowserConfig.javascript) {
                view.evaluateJavascript(Scripts.PASSWORD_WATCH, null)
            }
            Browser.emit("finished", id, state() + mapOf("url" to (url ?: "")))
            checkFits(view)
            view.postDelayed({ checkFits(view) }, 800)
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) {
            if (pendingCred != null && !isReload) offerPending()
            Browser.emit("url", id, state() + mapOf("url" to (url ?: "")))
        }

        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError
        ) {
            if (!request.isForMainFrame) return
            val fallback = pendingHttpFallback
            if (fallback != null) {
                pendingHttpFallback = null
                Browser.emit("httpsFailed", id, mapOf("url" to fallback))
            }
        }

        @SuppressLint("WebViewClientOnReceivedSslError")
        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            // Never proceed past a certificate error.
            handler.cancel()
            val fallback = pendingHttpFallback
            if (fallback != null) {
                pendingHttpFallback = null
                Browser.emit("httpsFailed", id, mapOf("url" to fallback))
            } else {
                Browser.emit("sslError", id, mapOf("url" to (error.url ?: "")))
            }
        }

        override fun shouldInterceptRequest(
            view: WebView,
            request: WebResourceRequest
        ): WebResourceResponse? {
            val host = request.url.host?.lowercase() ?: return null
            if (request.isForMainFrame) {
                pageHost = host
                blockedCount = 0
                scheduleBlockedEmit()
            } else if (BrowserConfig.blockTrackers &&
                !BrowserConfig.allowlist.contains(pageHost) &&
                !TrackerBlocker.sameSite(host, pageHost) &&
                TrackerBlocker.isBlocked(host)
            ) {
                blockedCount++
                Browser.countBlocked()
                scheduleBlockedEmit()
                return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
            }
            if (!request.isForMainFrame && BrowserConfig.speedMode &&
                !BrowserConfig.allowlist.contains(pageHost) &&
                !TrackerBlocker.sameSite(host, pageHost) &&
                Speed.isHeavy(host, request.url.toString(), pageHost)
            ) {
                return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
            }
            // DoH normally runs through DohProxy (Chromium keeps its own
            // stack); the interceptor is only the fallback for old WebViews.
            if (BrowserConfig.doh && !DohProxy.active) {
                return Doh.fetch(request, cookieManager)
            }
            return null
        }
    }

    private inner class Chrome : WebChromeClient() {
        private var customView: View? = null
        private var customCallback: CustomViewCallback? = null

        override fun onProgressChanged(view: WebView, newProgress: Int) {
            Browser.emit("progress", id, mapOf("progress" to newProgress))
        }

        override fun onReceivedTitle(view: WebView, title: String?) {
            Browser.emit("title", id, mapOf("title" to (title ?: ""), "url" to (view.url ?: "")))
        }

        override fun onShowFileChooser(
            webView: WebView,
            filePathCallback: ValueCallback<Array<Uri>>,
            fileChooserParams: FileChooserParams
        ): Boolean = activity.openFileChooser(filePathCallback, fileChooserParams)

        override fun onPermissionRequest(request: PermissionRequest) {
            // Camera / microphone / MIDI are not granted to sites (privacy).
            request.deny()
        }

        override fun onGeolocationPermissionsShowPrompt(
            origin: String?,
            callback: GeolocationPermissions.Callback?
        ) {
            callback?.invoke(origin, false, false)
        }

        override fun onShowCustomView(view: View, callback: CustomViewCallback) {
            if (customView != null) {
                callback.onCustomViewHidden()
                return
            }
            customView = view
            customCallback = callback
            activity.showFullscreen(view) { onHideCustomView() }
            Browser.emit("fullscreen", id, mapOf("on" to true))
        }

        fun exitFullscreen(): Boolean {
            if (customView == null) return false
            onHideCustomView()
            return true
        }

        override fun onHideCustomView() {
            val v = customView ?: return
            activity.hideFullscreen(v)
            customView = null
            customCallback?.onCustomViewHidden()
            customCallback = null
            Browser.emit("fullscreen", id, mapOf("on" to false))
        }
    }

    fun exitFullscreen(): Boolean = chrome.exitFullscreen()
}
