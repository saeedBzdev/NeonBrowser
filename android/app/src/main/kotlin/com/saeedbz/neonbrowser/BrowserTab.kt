package com.saeedbz.neonbrowser

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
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
import android.util.Base64
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.JavascriptInterface
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.ScriptHandler
import androidx.webkit.WebMessageCompat
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.SecureRandom
import java.util.concurrent.ConcurrentHashMap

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

    /**
     * True when this tab's renderer process died (feature 1: crash
     * isolation). The WebView is destroyed and Dart shows an in-tab error
     * card; other tabs and the app are unaffected. [Browser.recreateTab]
     * builds a fresh WebView at the same URL when the user taps Reload.
     */
    @Volatile var crashed = false

    /** The platform view currently showing this tab (see NeonWebViewFactory). */
    var ownerViewId = -1

    @Volatile private var pageHost = ""
    @Volatile private var blockedCount = 0
    @Volatile private var blockedEmitScheduled = false

    /** http:// URL we upgraded to https://, kept until the https load works. */
    private var pendingHttpFallback: String? = null

    private var fingerprintScript: ScriptHandler? = null
    /** Handler of the ad-gap / cookie-banner cleanup script (feature 6). */
    private var adGapScript: ScriptHandler? = null
    private var scrollAcc = 0f
    private var lastScrollEmit = 0L
    /** Last dock direction sent to Dart: 1 collapse, -1 expand, 0 top, 2 unknown. */
    private var scrollDir = 2
    private var lastProgress = -1

    // ---- Neon Extensions (userscripts) ----
    /** Secret shared only with this tab's injected userscript wrappers. */
    private val usToken = randomHex(16)
    /** Random names: the bridge object and the per-frame callback hub. */
    private val usBridgeName = "__neon_" + randomHex(5)
    private val usHubName = "__neonH_" + randomHex(5)
    private val usHandlers = ArrayList<ScriptHandler>()
    // ---- Password bridge (see installPasswordBridge); declared before
    // init {} because configure() installs it there. ----
    /** Random name of the WebMessageListener object the watcher posts to. */
    private val pwBridgeName = "__neonP_" + randomHex(5)
    /** Per-page secret for the password bridge; rotated on every page start. */
    @Volatile private var pwToken = randomHex(16)
    private var pwBridgeReady = false
    /** Origin the current fill suggestion was made for ("" = none). */
    private var pwSuggestOrigin = ""
    // ---- Page translation (see Translator.kt / TranslateScripts.kt) ----
    /** Random per-tab name of the page-side translator object. */
    private val trName = "__neonTr_" + randomHex(5)
    /** Bumped on every page start: answers for an older page are dropped. */
    private var trGen = 0
    /** Bumped on every translate / show-original: older batches are dropped. */
    private var trRun = 0
    private var trActive = false
    private var trBusy = false
    private var trAnnounced = false
    private var trTarget = ""
    private var trSource = ""
    private var trChars = 0
    private var trOfferGen = -1
    private val trPoll = Runnable { trPump() }
    /** Old WebViews without document-start scripts: injected on page finish. */
    private var usFallback: List<String> = emptyList()
    /** Userscript menu commands of the current page (key -> label). */
    private val usCommands = LinkedHashMap<String, String>()
    private var usCommandsEmitScheduled = false
    private val usRequests = ConcurrentHashMap<String, HttpURLConnection>()
    @Volatile private var userAgent = ""
    /**
     * True while the tab shows a YouTube page: compatibility mode (see
     * [SiteCompat]): stock UA, third-party cookies, no request handling and
     * no app scripts.
     */
    @Volatile private var compat = false
    @Volatile private var destroyed = false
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
        s.textZoom = BrowserConfig.textZoom
        applyUserAgent()
        applyDarkening()
        applyThirdPartyCookies()
        webView.isVerticalScrollBarEnabled = true
        webView.isHorizontalScrollBarEnabled = false
        webView.webViewClient = Client()
        webView.webChromeClient = chrome
        webView.setDownloadListener { url, userAgent, contentDisposition, mimeType, _ ->
            activity.askNotificationPermission()
            if (url.startsWith("blob:") || url.startsWith("data:")) {
                saveInPage(url, URLUtilName.guess(url, contentDisposition, mimeType))
                return@setDownloadListener
            }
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
        applyAdGap()
        installPasswordBridge()
        webView.addJavascriptInterface(UsBridge(), usBridgeName)
        applyUserScripts()
    }

    // ---- Neon Extensions (see UserScripts.kt / Scripts.US_PRELUDE) ----

    /** (Re-)registers the enabled userscripts for every new document. */
    fun applyUserScripts() {
        usHandlers.forEach {
            try {
                it.remove()
            } catch (e: Exception) {
                // ignore
            }
        }
        usHandlers.clear()
        usFallback = emptyList()
        if (!BrowserConfig.javascript) return
        val scripts = UserScripts.active(activity)
        if (scripts.isEmpty()) return
        val wrapped = scripts.map { UserScripts.wrap(it, usBridgeName, usToken, usHubName) }
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            for (code in wrapped) {
                try {
                    usHandlers.add(WebViewCompat.addDocumentStartJavaScript(webView, code, setOf("*")))
                } catch (e: Exception) {
                    // Skipped; the others still run.
                }
            }
        } else {
            usFallback = wrapped
        }
    }

    /** Userscript menu commands on the current page, for the ⋯ menu. */
    fun commandsList(): List<Map<String, String>> =
        usCommands.map { mapOf("key" to it.key, "name" to it.value) }

    fun runCommand(key: String) {
        webView.evaluateJavascript(
            "(function(h,k){var f=window[h];if(f)f.cmd(k);})(" +
                org.json.JSONObject.quote(usHubName) + "," + org.json.JSONObject.quote(key) + ")",
            null
        )
    }

    private fun scheduleCommandsEmit() {
        if (usCommandsEmitScheduled) return
        usCommandsEmitScheduled = true
        main.postDelayed({
            usCommandsEmitScheduled = false
            Browser.emit("usCommands", id, mapOf("commands" to commandsList()))
        }, 300)
    }

    /** blob:/data: download: read it in the page and save it natively. */
    private fun saveInPage(url: String, name: String) {
        if (url.startsWith("data:")) {
            Thread {
                val ok = saveDataUrl(url, name)
                main.post {
                    if (ok != null) Browser.emit("download", id, mapOf("name" to ok))
                    else Browser.emit("downloadFailed", id, mapOf("url" to ""))
                }
            }.start()
            return
        }
        webView.evaluateJavascript(
            Scripts.blobSave(
                org.json.JSONObject.quote(url), org.json.JSONObject.quote(usBridgeName),
                org.json.JSONObject.quote(usToken), org.json.JSONObject.quote(name)
            ),
            null
        )
    }

    private fun saveDataUrl(url: String, name: String): String? {
        return try {
            val comma = url.indexOf(',')
            if (comma < 0) return null
            val head = url.substring(5, comma)
            val mime = head.substringBefore(';').ifEmpty { "application/octet-stream" }
            val body = url.substring(comma + 1)
            val bytes = if (head.contains(";base64")) Base64.decode(body, Base64.DEFAULT)
            else Uri.decode(body).toByteArray()
            Downloads.saveBytes(activity, name, mime, bytes, incognito)
        } catch (e: Exception) {
            null
        }
    }

    private fun httpRequest(rid: String, req: org.json.JSONObject) {
        val out = org.json.JSONObject()
        var conn: HttpURLConnection? = null
        try {
            var url = req.optString("url")
            val method = req.optString("method", "GET").uppercase()
            val binary = req.optBoolean("binary")
            val timeout = req.optInt("timeout", 0).let { if (it <= 0) 30_000 else it.coerceIn(1_000, 120_000) }
            val headers = req.optJSONObject("headers")
            val body: ByteArray? = when {
                req.has("dataB64") -> Base64.decode(req.optString("dataB64"), Base64.DEFAULT)
                req.has("data") -> req.optString("data").toByteArray(Charsets.UTF_8)
                else -> null
            }
            var redirects = 0
            while (true) {
                if (!url.startsWith("http://") && !url.startsWith("https://")) throw java.io.IOException("bad url")
                val c = URL(url).openConnection() as HttpURLConnection
                conn = c
                usRequests[rid] = c
                c.instanceFollowRedirects = false
                c.connectTimeout = timeout
                c.readTimeout = timeout
                c.requestMethod = method
                var hasCookie = false
                var hasUa = false
                if (headers != null) {
                    val it = headers.keys()
                    while (it.hasNext()) {
                        val k = it.next()
                        val lk = k.lowercase()
                        if (lk == "host" || lk == "content-length" || lk == "connection") continue
                        if (lk == "cookie") hasCookie = true
                        if (lk == "user-agent") hasUa = true
                        c.setRequestProperty(k, headers.optString(k))
                    }
                }
                if (!hasUa && userAgent.isNotEmpty()) c.setRequestProperty("User-Agent", userAgent)
                if (!hasCookie && !req.optBoolean("anonymous")) {
                    cookieManager?.getCookie(url)?.takeIf { it.isNotEmpty() }?.let { c.setRequestProperty("Cookie", it) }
                }
                val user = req.optString("user")
                if (user.isNotEmpty()) {
                    val token = Base64.encodeToString(
                        "$user:${req.optString("password")}".toByteArray(), Base64.NO_WRAP
                    )
                    c.setRequestProperty("Authorization", "Basic $token")
                }
                if (body != null && method != "GET" && method != "HEAD") {
                    c.doOutput = true
                    c.setFixedLengthStreamingMode(body.size)
                    c.outputStream.use { it.write(body) }
                }
                val code = c.responseCode
                val loc = c.getHeaderField("Location")
                if (code in 300..399 && !loc.isNullOrEmpty() && redirects < 8) {
                    url = URL(URL(url), loc).toString()
                    redirects++
                    c.disconnect()
                    continue
                }
                val stream = (if (code >= 400) c.errorStream else c.inputStream)
                val bytes = stream?.use { input ->
                    val buf = ByteArrayOutputStream()
                    val chunk = ByteArray(32 * 1024)
                    while (true) {
                        val n = input.read(chunk)
                        if (n < 0) break
                        buf.write(chunk, 0, n)
                        if (buf.size() > 40 * 1024 * 1024) throw java.io.IOException("response too large")
                    }
                    buf.toByteArray()
                } ?: ByteArray(0)
                val sb = StringBuilder()
                c.headerFields.forEach { (k, v) ->
                    if (k != null) v.forEach { sb.append(k.lowercase()).append(": ").append(it).append("\r\n") }
                }
                val type = c.contentType ?: ""
                out.put("status", code).put("statusText", c.responseMessage ?: "")
                    .put("finalUrl", url).put("headers", sb.toString()).put("type", type)
                    .put("size", bytes.size)
                if (binary) {
                    out.put("b64", Base64.encodeToString(bytes, Base64.NO_WRAP))
                } else {
                    val mime = req.optString("mime").ifEmpty { type }
                    val cs = Regex("charset=([\\w-]+)", RegexOption.IGNORE_CASE).find(mime)?.groupValues?.get(1)
                    val charset = try {
                        if (cs != null) charset(cs) else Charsets.UTF_8
                    } catch (e: Exception) {
                        Charsets.UTF_8
                    }
                    out.put("text", String(bytes, charset))
                }
                break
            }
        } catch (e: java.net.SocketTimeoutException) {
            out.put("error", "timeout").put("timeout", true)
        } catch (e: Exception) {
            out.put("error", e.message ?: e.javaClass.simpleName)
        } finally {
            usRequests.remove(rid)
            try { conn?.disconnect() } catch (e: Exception) { /* ignore */ }
        }
        val js = "(function(h){var f=window[h];if(f)f(" + org.json.JSONObject.quote(rid) + "," +
            out.toString() + ");})(" + org.json.JSONObject.quote(usHubName) + ")"
        main.post { if (!destroyed) webView.evaluateJavascript(js, null) }
    }

    /** JavaScript side of the GM_* layer; every call carries the tab token. */
    private inner class UsBridge {
        private fun ok(t: String?) = t == usToken
        private val values get() =
            activity.getSharedPreferences("neon_us_values", Context.MODE_PRIVATE)
        private fun vkey(sid: String, key: String) = sid + "\u0000" + key

        @JavascriptInterface
        fun getValue(t: String?, sid: String?, key: String?): String? {
            if (!ok(t) || sid == null || key == null) return null
            return values.getString(vkey(sid, key), null)
        }

        @JavascriptInterface
        fun setValue(t: String?, sid: String?, key: String?, json: String?) {
            if (!ok(t) || sid == null || key == null || json == null) return
            if (json.length > 2 * 1024 * 1024) return
            values.edit().putString(vkey(sid, key), json).apply()
        }

        @JavascriptInterface
        fun deleteValue(t: String?, sid: String?, key: String?) {
            if (!ok(t) || sid == null || key == null) return
            values.edit().remove(vkey(sid, key)).apply()
        }

        @JavascriptInterface
        fun listValues(t: String?, sid: String?): String {
            if (!ok(t) || sid == null) return "[]"
            val prefix = sid + "\u0000"
            val arr = org.json.JSONArray()
            values.all.keys.filter { it.startsWith(prefix) }.forEach { arr.put(it.substring(prefix.length)) }
            return arr.toString()
        }

        @JavascriptInterface
        fun xhr(t: String?, rid: String?, json: String?): Boolean {
            if (!ok(t) || rid == null || json == null) return false
            val req = try {
                org.json.JSONObject(json)
            } catch (e: Exception) {
                return false
            }
            val url = req.optString("url")
            if (!url.startsWith("http://") && !url.startsWith("https://")) return false
            UserScripts.io.execute { httpRequest(rid, req) }
            return true
        }

        @JavascriptInterface
        fun abort(t: String?, rid: String?) {
            if (!ok(t) || rid == null) return
            usRequests.remove(rid)?.let { c -> UserScripts.io.execute { try { c.disconnect() } catch (e: Exception) { /* ignore */ } } }
        }

        @JavascriptInterface
        fun download(t: String?, url: String?, name: String?): Boolean {
            if (!ok(t) || url == null) return false
            if (!url.startsWith("http://") && !url.startsWith("https://")) return false
            main.post {
                activity.askNotificationPermission()
                val saved = Downloads.start(
                    activity, url, userAgent, null, null, cookieManager, incognito,
                    fileName = name?.takeIf { it.isNotBlank() }
                )
                if (saved != null) Browser.emit("download", id, mapOf("name" to saved))
                else Browser.emit("downloadFailed", id, mapOf("url" to url))
            }
            return true
        }

        @JavascriptInterface
        fun saveData(t: String?, name: String?, mime: String?, b64: String?): Boolean {
            if (!ok(t)) return false
            if (b64.isNullOrEmpty()) {
                main.post { Browser.emit("downloadFailed", id, mapOf("url" to "")) }
                return false
            }
            val bytes = try {
                Base64.decode(b64, Base64.DEFAULT)
            } catch (e: Exception) {
                return false
            }
            val n = name?.takeIf { it.isNotBlank() } ?: URLUtilName.guess("", null, mime)
            UserScripts.io.execute {
                val saved = Downloads.saveBytes(activity, n, mime, bytes, incognito)
                main.post {
                    activity.askNotificationPermission()
                    if (saved != null) Browser.emit("download", id, mapOf("name" to saved))
                    else Browser.emit("downloadFailed", id, mapOf("url" to ""))
                }
            }
            return true
        }

        @JavascriptInterface
        fun openTab(t: String?, url: String?, background: Boolean) {
            if (!ok(t) || url == null) return
            if (!url.startsWith("http://") && !url.startsWith("https://")) return
            main.post {
                Browser.emit("usOpenTab", id, mapOf("url" to url, "background" to background, "incognito" to incognito))
            }
        }

        @JavascriptInterface
        fun clipboard(t: String?, text: String?) {
            if (!ok(t) || text == null) return
            main.post {
                try {
                    val cm = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    cm.setPrimaryClip(ClipData.newPlainText("NeonBrowser", text))
                } catch (e: Exception) {
                    // ignore
                }
            }
        }

        @JavascriptInterface
        fun notify(t: String?, text: String?) {
            if (!ok(t) || text.isNullOrBlank()) return
            main.post { Browser.emit("usNotice", id, mapOf("text" to text.take(300))) }
        }

        @JavascriptInterface
        fun menu(t: String?, key: String?, name: String?) {
            if (!ok(t) || key == null || name == null) return
            main.post {
                if (usCommands.size < 40) usCommands[key] = name.take(80)
                scheduleCommandsEmit()
            }
        }

        @JavascriptInterface
        fun menuRemove(t: String?, key: String?) {
            if (!ok(t) || key == null) return
            main.post {
                if (usCommands.remove(key) != null) scheduleCommandsEmit()
            }
        }
    }

    // ---- Passwords (see Passwords.kt / Scripts.passwordWatch) ----

    /** Captured on submit; kept in memory only until offered. */
    private var pendingCred: Triple<String, String, String>? = null
    /** Offered to the user, waiting for "Save". */
    private var offeredCred: Triple<String, String, String>? = null
    private var suggestedThisPage = false
    private val offerLater = Runnable { offerPending() }

    /**
     * Password bridge. Not an addJavascriptInterface object (those are
     * reachable from every frame of every origin): a WebMessageListener
     * whose callback gets the sender's frame and origin from Chromium
     * itself. Only the top-level main frame is listened to, only while its
     * origin equals the tab's current page origin, and every message must
     * carry [pwToken], a per-page random secret that only the main frame
     * receives (via evaluateJavascript, see [Scripts.passwordWatch]).
     * Old WebViews without WEB_MESSAGE_LISTENER get no password bridge at
     * all (no save offers, no fill suggestions) instead of a weaker one.
     */

    private fun installPasswordBridge() {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) return
        try {
            WebViewCompat.addWebMessageListener(
                webView, pwBridgeName, setOf("*"),
                object : WebViewCompat.WebMessageListener {
                    override fun onPostMessage(
                        view: WebView,
                        message: WebMessageCompat,
                        sourceOrigin: Uri,
                        isMainFrame: Boolean,
                        replyProxy: JavaScriptReplyProxy
                    ) {
                        onPwMessage(message.data, sourceOrigin, isMainFrame)
                    }
                }
            )
            pwBridgeReady = true
        } catch (e: Exception) {
            android.util.Log.w("NeonTab", "password bridge unavailable", e)
        }
    }

    /** Runs on the UI thread (WebMessageListener contract). */
    private fun onPwMessage(data: String?, sourceOrigin: Uri, isMainFrame: Boolean) {
        if (destroyed || !isMainFrame || data == null || data.length > 4096) return
        if (!BrowserConfig.passwords) return
        val url = webView.url ?: return
        val origin = Passwords.exactOrigin(url)
        if (origin.isEmpty() || Passwords.exactOrigin(sourceOrigin.toString()) != origin) return
        val msg = try {
            org.json.JSONObject(data)
        } catch (e: Exception) {
            return
        }
        if (msg.optString("t") != pwToken) return
        when (msg.optString("k")) {
            "submit" -> {
                val u = msg.optString("u")
                val p = msg.optString("p")
                if (p.isEmpty() || p.length > 512 || u.length > 512) return
                pendingCred = Triple(origin, u, p)
                main.removeCallbacks(offerLater)
                main.postDelayed(offerLater, 3500)
            }
            "ready" -> suggestFill(origin)
        }
    }

    /** The JS watcher for this page, bound to this page's token and origin. */
    private fun passwordWatchScript(): String? {
        if (!pwBridgeReady) return null
        val origin = Passwords.exactOrigin(webView.url ?: return null)
        if (origin.isEmpty()) return null
        return Scripts.passwordWatch(
            org.json.JSONObject.quote(pwBridgeName),
            org.json.JSONObject.quote(pwToken),
            org.json.JSONObject.quote(origin)
        )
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

    /**
     * A login form showed up in the main frame: offer the saved accounts
     * for exactly this origin (usernames only). Nothing is filled here; the
     * app shows a chip and [fill] runs only when the user taps it.
     */
    private fun suggestFill(origin: String) {
        if (suggestedThisPage || !BrowserConfig.passwords) return
        val entries = Passwords.forUrl(activity, origin)
        if (entries.isEmpty()) return
        suggestedThisPage = true
        pwSuggestOrigin = origin
        Browser.emit(
            "pwSuggest", id,
            mapOf(
                "site" to Passwords.siteOf(origin),
                "accounts" to entries.map { mapOf("id" to it.id, "username" to it.username) }
            )
        )
    }

    private fun clearSuggestion() {
        if (pwSuggestOrigin.isEmpty()) return
        pwSuggestOrigin = ""
        Browser.emit("pwSuggestClear", id, emptyMap())
    }

    /**
     * Fills a saved login after the user tapped the suggestion. Refused
     * unless the main frame is still on the exact origin the suggestion was
     * made for and the login belongs to that origin; the script runs in the
     * main frame only and checks location.origin again before writing.
     */
    fun fill(credId: Long): Boolean {
        if (!BrowserConfig.passwords) return false
        val url = webView.url ?: return false
        val origin = Passwords.exactOrigin(url)
        if (origin.isEmpty() || origin != pwSuggestOrigin) return false
        val e = Passwords.forUrl(activity, origin).firstOrNull { it.id == credId } ?: return false
        if (Passwords.exactOrigin(e.origin) != origin) return false
        webView.evaluateJavascript(
            Scripts.passwordFill(
                org.json.JSONObject.quote(origin),
                org.json.JSONObject.quote(e.username),
                org.json.JSONObject.quote(e.password)
            ),
            null
        )
        return true
    }

    // ---- Page translation ----

    /**
     * Pages that may be translated: http(s) only (no file://, data:,
     * about: or app pages) and never a YouTube compatibility-mode page.
     */
    private fun translatable(url: String?): Boolean {
        if (url == null) return false
        if (!url.startsWith("https://") && !url.startsWith("http://")) return false
        return !SiteCompat.isCompatUrl(url)
    }

    private fun emitTranslate(state: String, error: String = "") {
        Browser.emit(
            "translate", id,
            mapOf(
                "state" to state, "source" to trSource, "target" to trTarget,
                "url" to (webView.url ?: ""), "error" to error,
                "translated" to trAnnounced
            )
        )
    }

    /**
     * Translates the current page in place to [target] (base language
     * code). [manual] is true when the user tapped "Translate": private
     * tabs translate only then, never automatically. The page text is
     * pulled in batches by evaluateJavascript (main frame only), sent to
     * Google from here, and written back; while translated the page is
     * polled for new text (the page-side MutationObserver queues it).
     */
    fun translate(target: String, manual: Boolean): Boolean {
        val url = webView.url
        if (!translatable(url)) {
            emitTranslate("failed", "unavailable")
            return false
        }
        if (incognito && !manual) return false
        // Per-site "never translate" blocks the automatic path (feature 7).
        if (!manual && BrowserConfig.siteValue(
                SiteCompat.hostOf(webView.url ?: "") ?: "", "translate") == false
        ) return false
        if (!BrowserConfig.javascript) {
            emitTranslate("failed", "javascript")
            return false
        }
        val tl = Translator.normalize(target)
        if (tl.isEmpty()) return false
        main.removeCallbacks(trPoll)
        trTarget = tl
        trActive = true
        trAnnounced = false
        trChars = 0
        trBusy = true
        val run = ++trRun
        emitTranslate("translating")
        webView.evaluateJavascript(
            TranslateScripts.start(
                org.json.JSONObject.quote(trName), org.json.JSONObject.quote(tl), isRtl(tl)
            )
        ) { value ->
            if (run != trRun || destroyed) return@evaluateJavascript
            trBusy = false
            if (value == null || value == "null" || value == "-1") {
                trActive = false
                emitTranslate("failed", "script")
                return@evaluateJavascript
            }
            trPump()
        }
        return true
    }

    /** "Show original": puts back every string the translator changed. */
    fun showOriginal() {
        val was = trActive || trAnnounced
        trRun++
        trActive = false
        trAnnounced = false
        trBusy = false
        main.removeCallbacks(trPoll)
        webView.evaluateJavascript(TranslateScripts.restore(org.json.JSONObject.quote(trName)), null)
        if (was) emitTranslate("original")
    }

    private fun isRtl(code: String) = code in setOf("fa", "ar", "he", "ur", "ps", "ckb", "yi", "sd", "ug", "dv")

    /** Pulls, translates and writes back one batch; then the next one. */
    private fun trPump() {
        if (!trActive || trBusy || destroyed) return
        trBusy = true
        val run = trRun
        val q = org.json.JSONObject.quote(trName)
        webView.evaluateJavascript(
            TranslateScripts.collect(q, Translator.MAX_REQUEST_CHARS, Translator.MAX_REQUEST_SEGMENTS)
        ) { value ->
            if (run != trRun || !trActive || destroyed) return@evaluateJavascript
            val batch = parseBatch(value)
            if (batch.isEmpty()) {
                trBusy = false
                if (!trAnnounced) {
                    trAnnounced = true
                    emitTranslate("translated")
                }
                // Dynamic content: look again shortly while translated.
                main.postDelayed(trPoll, TR_POLL_MS)
                return@evaluateJavascript
            }
            val chars = batch.sumOf { it.second.length }
            if (trChars + chars > TR_MAX_CHARS) {
                // A page that keeps producing text (infinite feeds, tickers)
                // is not sent to Google forever.
                trBusy = false
                android.util.Log.w(TAG_TR, "page text limit reached; dynamic translation stopped")
                if (!trAnnounced) {
                    trAnnounced = true
                    emitTranslate("translated")
                }
                return@evaluateJavascript
            }
            trChars += chars
            val target = trTarget
            Translator.io.execute {
                val res = try {
                    Translator.translate(batch.map { it.second }, target)
                } catch (e: Exception) {
                    android.util.Log.w(TAG_TR, "translate failed: ${e.javaClass.simpleName}: ${e.message}")
                    null
                }
                main.post {
                    if (run != trRun || !trActive || destroyed) return@post
                    if (res == null) {
                        trBusy = false
                        val first = !trAnnounced
                        trActive = false
                        main.removeCallbacks(trPoll)
                        // Nothing usable yet: put the page back as it was.
                        if (first) {
                            webView.evaluateJavascript(TranslateScripts.restore(q), null)
                        }
                        trAnnounced = !first
                        emitTranslate("failed", "network")
                        return@post
                    }
                    if (res.source.isNotEmpty()) trSource = res.source
                    val out = org.json.JSONArray()
                    batch.forEachIndexed { i, (sid, _) ->
                        out.put(org.json.JSONArray().put(sid).put(res.texts[i]))
                    }
                    webView.evaluateJavascript(
                        TranslateScripts.apply(q, org.json.JSONObject.quote(out.toString()))
                    ) {
                        if (run != trRun) return@evaluateJavascript
                        trBusy = false
                        trPump()
                    }
                }
            }
        }
    }

    /** evaluateJavascript answer (a JSON-quoted JSON array) -> (id, text). */
    private fun parseBatch(value: String?): List<Pair<Int, String>> {
        if (value.isNullOrEmpty() || value == "null") return emptyList()
        return try {
            val str = org.json.JSONTokener(value).nextValue() as? String ?: return emptyList()
            val arr = org.json.JSONArray(str)
            val out = ArrayList<Pair<Int, String>>(arr.length())
            for (i in 0 until arr.length()) {
                val e = arr.optJSONArray(i) ?: continue
                val text = e.optString(1)
                if (text.isNotEmpty()) out.add(e.optInt(0) to text)
            }
            out
        } catch (e: Exception) {
            android.util.Log.w(TAG_TR, "bad batch from page", e)
            emptyList()
        }
    }

    /**
     * After a page loads, works out its language (html lang, checked
     * against the script of its visible text; otherwise a ~300 character
     * sample is sent to Google's detector) and tells Dart, which decides
     * whether to offer, auto-translate or stay quiet. Not on private tabs,
     * YouTube, non-http pages, sites on the never list, or when both
     * "Offer to translate" is off and no language is set to "always".
     */
    private fun maybeOfferTranslation(view: WebView, url: String?) {
        if (incognito || destroyed || !translatable(url) || !BrowserConfig.javascript) return
        if (!BrowserConfig.translateOffer && BrowserConfig.translateAlways.isEmpty()) return
        if (trActive || trOfferGen == trGen) return
        val host = (SiteCompat.hostOf(url) ?: return).removePrefix("www.")
        if (BrowserConfig.translateNeverSites.contains(host)) return
        // Per-site "never translate" (feature 7).
        if (BrowserConfig.siteValue(host, "translate") == false) return
        trOfferGen = trGen
        val gen = trGen
        view.evaluateJavascript(TranslateScripts.PROBE) { value ->
            if (gen != trGen || destroyed) return@evaluateJavascript
            val probe = try {
                val str = org.json.JSONTokener(value ?: "").nextValue() as? String
                if (str.isNullOrEmpty()) null else org.json.JSONObject(str)
            } catch (e: Exception) {
                android.util.Log.w(TAG_TR, "bad probe answer", e)
                null
            } ?: return@evaluateJavascript
            if (probe.optInt("letters") < 40) return@evaluateJavascript
            val declared = Translator.normalize(probe.optString("lang"))
            val script = probe.optString("script")
            if (declared.isNotEmpty() && scriptFits(declared, script)) {
                emitOffer(declared, url ?: "")
                return@evaluateJavascript
            }
            val sample = probe.optString("sample")
            if (sample.isBlank()) return@evaluateJavascript
            Translator.io.execute {
                val src = Translator.detect(sample)
                main.post {
                    if (gen == trGen && !destroyed && src.isNotEmpty()) emitOffer(src, url ?: "")
                }
            }
        }
    }

    private fun emitOffer(lang: String, url: String) {
        Browser.emit("translateOffer", id, mapOf("lang" to lang, "url" to url))
    }

    /** False when the declared language can't be written in the page's main script. */
    private fun scriptFits(lang: String, script: String): Boolean {
        val expected = when (lang) {
            "fa", "ar", "ur", "ps", "ckb", "ku", "sd", "ug" -> "arabic"
            "ru", "uk", "bg", "sr", "be", "kk", "mk", "mn", "ky", "tg" -> "cyrillic"
            "he", "yi" -> "hebrew"
            "el" -> "greek"
            "hi", "mr", "ne", "sa" -> "devanagari"
            "th" -> "thai"
            "ko" -> "hangul"
            "ja" -> "kana"
            "zh" -> "cjk"
            else -> "latin"
        }
        if (script.isEmpty()) return true
        if (expected == script) return true
        // Japanese pages without kana in the sample look like Chinese.
        if (expected == "kana" && script == "cjk") return true
        // Serbian / Kurdish / Mongolian etc. are also written in Latin.
        return expected != "latin" && script == "latin" && lang in setOf("sr", "ku", "mn", "uz", "kk")
    }

    /** Re-applies settings after the user changed them in Settings. */
    fun applySettings() {
        webView.settings.javaScriptEnabled = effectiveJs(webView.url)
        webView.settings.textZoom = BrowserConfig.textZoom
        applyUserAgent()
        applyDarkening()
        applyThirdPartyCookies()
        applyAntiFingerprint()
        applyAdGap()
        applyUserScripts()
    }

    // ---- Per-site settings (feature 7: BrowserConfig.siteSettings) ----

    /** Effective JavaScript switch for [url]: per-site override, else global. */
    private fun effectiveJs(url: String?): Boolean =
        BrowserConfig.siteValue(SiteCompat.hostOf(url ?: "") ?: "", "js")
            ?: BrowserConfig.javascript

    /** Effective "allow third-party cookies" for [url]: per-site, else global. */
    private fun effectiveCookies(url: String?): Boolean =
        BrowserConfig.siteValue(SiteCompat.hostOf(url ?: "") ?: "", "cookies")
            ?: !BrowserConfig.blockThirdPartyCookies

    /**
     * Applies the per-site overrides for [url]'s host before a navigation:
     * JavaScript, desktop UA and (below) cookies. Fail-open: an unknown or
     * missing override just inherits the global setting.
     */
    private fun applyPerSite(url: String?) {
        webView.settings.javaScriptEnabled = effectiveJs(url)
        // Per-site "request desktop site": a UA change makes WebView reload
        // the page by itself (same mechanism as setDesktop).
        BrowserConfig.siteValue(SiteCompat.hostOf(url ?: "") ?: "", "desktop")?.let { want ->
            if (desktop != want && !wantsCompat(url)) {
                desktop = want
                applyUserAgent()
            }
        }
    }

    // ---- Ad-gap hiding + cookie banners (feature 6) ----

    /**
     * Registers Scripts.AD_GAP_CLEANUP at document start, only while
     * tracker blocking is on and not in compatibility mode. Never breaks
     * the page: registration failure just means no cleanup.
     */
    private fun applyAdGap() {
        try {
            adGapScript?.remove()
        } catch (e: Exception) {
            // ignore
        }
        adGapScript = null
        if (!BrowserConfig.blockTrackers || compat || !BrowserConfig.javascript) return
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            try {
                adGapScript = WebViewCompat.addDocumentStartJavaScript(
                    webView, Scripts.AD_GAP_CLEANUP, setOf("*")
                )
            } catch (e: Exception) {
                adGapScript = null
            }
        }
    }

    /**
     * YouTube plays only for a coherent, unmodified browser. Our Chrome-like
     * UA (no "; wv" / "Version/4.0") no longer contains WebView's default
     * UA, so WebView keeps sending `Sec-CH-UA: "Android WebView"` and blanks
     * every high-entropy client hint, and the tracker blocker breaks the
     * page's ad requests. See [SiteCompat] for what compatibility mode turns
     * off on these sites.
     */
    private fun wantsCompat(url: String?): Boolean = SiteCompat.isCompatUrl(url)

    /** Switches compatibility mode for [url]'s site; true when it changed. */
    private fun syncSiteModeFor(url: String?): Boolean {
        val want = wantsCompat(url)
        if (want == compat) return false
        compat = want
        applyUserAgent()
        applyThirdPartyCookies()
        return true
    }

    /** Third-party cookies: per-site override, else the user's global setting,
     *  always allowed in compatibility mode. */
    private fun applyThirdPartyCookies() {
        val accept = compat || effectiveCookies(webView.url)
        try {
            // Per-WebView switch; also applies to a private-profile WebView.
            CookieManager.getInstance().setAcceptThirdPartyCookies(webView, accept)
        } catch (e: Exception) {
            android.util.Log.w("NeonTab", "setAcceptThirdPartyCookies failed", e)
        }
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
            // Stock WebView UA: keeps UA and client hints consistent.
            compat -> base
            BrowserConfig.antiFingerprint ->
                "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) " +
                    "Chrome/$major.0.0.0 Mobile Safari/537.36"
            // Plain Chrome UA: without "; wv" sites treat us as a browser.
            else -> base.replace("; wv", "").replace(Regex("Version/\\d+(\\.\\d+)* "), "")
        }
        if (webView.settings.userAgentString != ua) webView.settings.userAgentString = ua
        userAgent = ua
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
                    webView, SiteCompat.guardScript(Scripts.ANTI_FINGERPRINT), setOf("*")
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
        syncSiteModeFor(raw)
        // Per-site overrides (JS / desktop) must be in place before the load.
        applyPerSite(raw)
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
        syncSiteModeFor(raw)
        applyPerSite(raw)
        webView.loadUrl(raw)
    }

    fun setDesktop(on: Boolean) {
        if (desktop == on) return
        desktop = on
        compat = wantsCompat(webView.url)
        applyUserAgent()
        applyThirdPartyCookies()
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
        destroyed = true
        // A tab closed while its video is fullscreen must not leave the
        // custom view on the window.
        try {
            chrome.exitFullscreen()
        } catch (e: Exception) {
            android.util.Log.w("NeonTab", "exitFullscreen on destroy failed", e)
        }
        main.removeCallbacks(offerLater)
        main.removeCallbacks(trPoll)
        trActive = false
        detach()
        usRequests.values.forEach { c -> UserScripts.io.execute { try { c.disconnect() } catch (e: Exception) { /* ignore */ } } }
        usRequests.clear()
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
        // Compatibility mode: YouTube is HTTPS anyway; leave its URLs as they are.
        if (SiteCompat.isCompatPage(host)) return false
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

    /**
     * Perf (1.0.3): Dart only needs to know when the dock should collapse
     * or expand, so the direction logic runs here and an event is sent
     * only when it changes (or at most every 250 ms while it holds),
     * instead of ~20 channel messages per second of scrolling.
     */
    private fun onScroll(y: Int, dy: Int) {
        val yDp = y / density
        if (yDp <= 2f) {
            scrollAcc = 0f
            if (scrollDir != 0) {
                scrollDir = 0
                Browser.emit("scroll", id, mapOf("y" to yDp.toDouble(), "dy" to 0.0))
            }
            return
        }
        if (dy == 0) return
        val d = dy / density
        scrollAcc = if ((d > 0) == (scrollAcc > 0)) scrollAcc + d else d
        val dir = when {
            scrollAcc > 28f -> 1
            scrollAcc < -28f -> -1
            else -> return
        }
        val now = SystemClock.uptimeMillis()
        if (dir == scrollDir && now - lastScrollEmit < 250) return
        scrollDir = dir
        lastScrollEmit = now
        Browser.emit("scroll", id, mapOf("y" to yDp.toDouble(), "dy" to scrollAcc.toDouble()))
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
                        syncSiteModeFor(uri.toString())
                        view.loadUrl(uri.buildUpon().scheme("https").build().toString())
                        return true
                    }
                    // Entering / leaving YouTube: switch the UA first, then
                    // load with it (GET navigations only, POST bodies stay).
                    if (request.isForMainFrame && request.method.equals("GET", true) &&
                        wantsCompat(uri.toString()) != compat
                    ) {
                        syncSiteModeFor(uri.toString())
                        view.loadUrl(uri.toString())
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
            suggestedThisPage = false
            // New document: old token and suggestion die with the old page.
            pwToken = randomHex(16)
            clearSuggestion()
            // New document: any translation belongs to the old page.
            trGen++
            trRun++
            main.removeCallbacks(trPoll)
            trBusy = false
            trSource = ""
            if (trActive || trAnnounced) {
                trActive = false
                trAnnounced = false
                emitTranslate("original")
            }
            scrollDir = 2
            lastProgress = -1
            if (usCommands.isNotEmpty()) {
                usCommands.clear()
                scheduleCommandsEmit()
            }
            Uri.parse(url ?: "").host?.let { pageHost = it.lowercase() }
            // Back/forward and restored tabs skip shouldOverrideUrlLoading;
            // WebView reloads this page by itself after a UA change.
            if (url != null && (url.startsWith("https://") || url.startsWith("http://"))) {
                syncSiteModeFor(url)
                // Back / forward skip load(); keep the per-site overrides.
                applyPerSite(url)
            }
            if (BrowserConfig.antiFingerprint && !compat &&
                !WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
            ) {
                view.evaluateJavascript(Scripts.ANTI_FINGERPRINT, null)
            }
            Browser.emit("started", id, state() + mapOf("url" to (url ?: "")))
        }

        override fun onPageFinished(view: WebView, url: String?) {
            pendingHttpFallback = null
            // Compatibility mode: no app scripts on YouTube pages.
            val compatPage = SiteCompat.isCompatUrl(url)
            if (BrowserConfig.passwords && BrowserConfig.javascript && !compatPage) {
                passwordWatchScript()?.let { view.evaluateJavascript(it, null) }
            }
            Browser.emit("finished", id, state() + mapOf("url" to (url ?: "")))
            if (usFallback.isNotEmpty() && BrowserConfig.javascript) {
                usFallback.forEach { view.evaluateJavascript(it, null) }
            }
            // Old WebViews without document-start scripts: run the ad-gap /
            // cookie-banner cleanup once after the page loaded.
            if (adGapScript == null && BrowserConfig.blockTrackers && !compatPage &&
                BrowserConfig.javascript
            ) {
                try {
                    view.evaluateJavascript(Scripts.AD_GAP_CLEANUP, null)
                } catch (e: Exception) {
                    // ignore
                }
            }
            if (!compatPage) maybeOfferTranslation(view, url)
            if (compatPage) {
                Browser.emit("fits", id, mapOf("fits" to false))
            } else {
                checkFits(view)
                view.postDelayed({ if (!destroyed) checkFits(view) }, 800)
            }
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) {
            if (pendingCred != null && !isReload) offerPending()
            Browser.emit("url", id, state() + mapOf("url" to (url ?: "")))
        }

        /**
         * Feature 1 (crash isolation): the renderer process for THIS tab's
         * WebView died. Only this tab is affected — it is marked crashed and
         * its WebView is destroyed; Dart shows an in-tab error card with a
         * Reload button (Browser.recreateTab). Returning true tells Chromium
         * the app handled it, so the process keeps running for every other
         * tab. Fail-open: on any error here the tab is still just marked
         * crashed and browsing continues.
         */
        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            try {
                crashed = true
                val url = try { view.url ?: "" } catch (e: Exception) { "" }
                try {
                    detach()
                    view.stopLoading()
                    view.webChromeClient = null
                    view.webViewClient = WebViewClient()
                    view.destroy()
                } catch (e: Exception) {
                    android.util.Log.w("NeonTab", "destroy after render-process crash failed", e)
                }
                Browser.emit("crashed", id, mapOf("url" to url))
            } catch (e: Exception) {
                android.util.Log.w("NeonTab", "render-process-gone handling failed", e)
            }
            return true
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
            }
            // Compatibility mode (YouTube page, YouTube host or a YouTube
            // frame embedded elsewhere): WebView handles it untouched.
            if (SiteCompat.leaveAlone(pageHost, host, request.requestHeaders)) return null
            if (!request.isForMainFrame && BrowserConfig.blockTrackers &&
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
            // Perf: only steps of 10% (and 100) cross the channel; the pill's
            // fill animates smoothly in between.
            if (newProgress == lastProgress) return
            if (newProgress < 100 && lastProgress >= 0 && newProgress > lastProgress &&
                newProgress - lastProgress < 10
            ) return
            lastProgress = newProgress
            Browser.emit("progress", id, mapOf("progress" to newProgress))
        }

        /** Perf: don't mirror every page console message into logcat. */
        override fun onConsoleMessage(consoleMessage: ConsoleMessage?): Boolean = true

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
            if (destroyed) {
                callback.onCustomViewHidden()
                return
            }
            customView = view
            customCallback = callback
            if (!activity.showFullscreen(view) { onHideCustomView() }) {
                customView = null
                customCallback = null
                callback.onCustomViewHidden()
                return
            }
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

private const val TAG_TR = "NeonTranslate"
/** While translated: how often new page text is looked for. */
private const val TR_POLL_MS = 1500L
/** Most characters of one page sent for translation (dynamic text included). */
private const val TR_MAX_CHARS = 400_000

private val secureRandom = SecureRandom()

private fun randomHex(bytes: Int): String {
    val b = ByteArray(bytes)
    secureRandom.nextBytes(b)
    return b.joinToString("") { "%02x".format(it) }
}

/** File names for blob:/data: downloads. */
object URLUtilName {
    fun guess(url: String, contentDisposition: String?, mime: String?): String {
        val m = mime?.substringBefore(';')?.trim()?.takeIf { it.isNotEmpty() && it != "application/octet-stream" }
        val ext = m?.let { android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
        if (!contentDisposition.isNullOrEmpty() && url.startsWith("http")) {
            return android.webkit.URLUtil.guessFileName(url, contentDisposition, m)
        }
        val base = "download-" + java.text.SimpleDateFormat("yyyyMMdd-HHmmss", java.util.Locale.US).format(java.util.Date())
        return if (ext != null) "$base.$ext" else base
    }
}
