package com.saeedbz.neonbrowser

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.net.VpnService
import android.os.Handler
import android.os.Looper
import android.view.View
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewDatabase
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.Collections
import java.util.concurrent.atomic.AtomicLong

/**
 * Native side of the browser: tab registry, the `neon_browser/web`
 * MethodChannel (commands from Dart, events back to Dart) and the
 * platform-view factory that shows a tab's WebView inside Flutter
 * (Texture Layer Hybrid Composition, so Flutter's glass blur works on top
 * of web content).
 */
object Browser {
    const val CHANNEL = "neon_browser/web"
    const val VIEW_TYPE = "neon_browser/webview"
    const val INCOGNITO_PROFILE = "neon_incognito"

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var prefs: SharedPreferences? = null
    private var activity: MainActivity? = null
    val tabs = HashMap<Int, BrowserTab>()
    val httpExceptions: MutableSet<String> = Collections.synchronizedSet(HashSet())
    private val blockedTotal = AtomicLong(0)

    val privateProfilesSupported: Boolean by lazy {
        try {
            WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
        } catch (e: Exception) {
            false
        }
    }

    @Volatile private var incognitoCookieManager: CookieManager? = null

    fun incognitoCookies(): CookieManager? {
        if (!privateProfilesSupported) return CookieManager.getInstance()
        return incognitoCookieManager
    }

    fun attach(act: MainActivity, messenger: BinaryMessenger, sharedPrefs: SharedPreferences) {
        // Tabs created for an earlier activity hold its context: never reuse them.
        if (activity !== act && tabs.isNotEmpty()) {
            tabs.values.toList().forEach { it.destroy() }
            tabs.clear()
        }
        activity = act
        prefs = sharedPrefs
        BrowserConfig.load(sharedPrefs)
        blockedTotal.set(sharedPrefs.getLong("native_blockedTotal", 0L))
        WebView.setWebContentsDebuggingEnabled(BrowserConfig.devTools)
        Thread {
            TrackerBlocker.load(act)
            // Weekly auto-update of the tracker list (feature 5); the
            // bundled / last good list is used when it fails.
            try {
                TrackerBlocker.checkForUpdate(act)
            } catch (e: Exception) {
                // ignore
            }
        }.start()
        Doh.init(act)
        DohProxy.apply()
        Speed.scheduleSpare(act)
        // Neon Extensions: refresh week-old userscripts in the background.
        if (BrowserConfig.userScripts.isNotEmpty()) {
            Thread {
                try {
                    Thread.sleep(8000)
                } catch (e: InterruptedException) {
                    return@Thread
                }
                if (UserScripts.refreshStale(act)) {
                    main.post { tabs.values.forEach { it.applyUserScripts() } }
                }
            }.start()
        }
        // A private profile left over from a killed process is wiped.
        if (tabs.values.none { it.incognito }) deleteIncognitoProfile()
        val ch = MethodChannel(messenger, CHANNEL)
        ch.setMethodCallHandler { call, result -> handle(call, result) }
        channel = ch
    }

    fun detach() {
        Speed.dropSpare()
        tabs.values.toList().forEach { it.destroy() }
        tabs.clear()
        channel?.setMethodCallHandler(null)
        channel = null
        activity = null
        persistTotal()
    }

    fun emit(type: String, tabId: Int, data: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>(data)
        payload["type"] = type
        payload["id"] = tabId
        if (Looper.myLooper() == Looper.getMainLooper()) {
            channel?.invokeMethod("event", payload)
        } else {
            main.post { channel?.invokeMethod("event", payload) }
        }
    }

    fun countBlocked() {
        val n = blockedTotal.incrementAndGet()
        if (n % 25L == 0L) main.post { persistTotal() }
    }

    private fun persistTotal() {
        prefs?.edit()?.putLong("native_blockedTotal", blockedTotal.get())?.apply()
    }

    fun getOrCreate(act: MainActivity, id: Int, incognito: Boolean, url: String?, desktop: Boolean): BrowserTab {
        tabs[id]?.let { return it }
        if (incognito && privateProfilesSupported && incognitoCookieManager == null) {
            try {
                incognitoCookieManager =
                    ProfileStore.getInstance().getOrCreateProfile(INCOGNITO_PROFILE).cookieManager
            } catch (e: Exception) {
                incognitoCookieManager = null
            }
        }
        val tab = BrowserTab(id, incognito, act, desktop)
        tabs[id] = tab
        if (!incognito) Speed.scheduleSpare(act)
        if (!url.isNullOrEmpty()) tab.load(url)
        return tab
    }

    private fun closeTab(id: Int) {
        val tab = tabs.remove(id) ?: return
        tab.destroy()
        if (tab.incognito && tabs.values.none { it.incognito }) {
            // Last private tab gone: its cookies, storage and cache go too.
            main.postDelayed({ if (tabs.values.none { it.incognito }) deleteIncognitoProfile() }, 600)
        }
    }

    private fun deleteIncognitoProfile() {
        if (!privateProfilesSupported) return
        try {
            val store = ProfileStore.getInstance()
            store.getProfile(INCOGNITO_PROFILE)?.let { profile ->
                try {
                    profile.cookieManager.removeAllCookies(null)
                    profile.webStorage.deleteAllData()
                } catch (e: Exception) {
                    // ignore
                }
            }
            store.deleteProfile(INCOGNITO_PROFILE)
        } catch (e: Exception) {
            // Still in use: wiped again next time.
        }
        incognitoCookieManager = null
    }

    /** Fire button / logout: every tab, cookie, cache, storage and permission. */
    private fun clearAllData(ctx: Context, done: () -> Unit) {
        // v1.2-verify: detach the tabs first, then destroy them after this
        // handler returns. webView.destroy() must stay on the main thread
        // (off-thread destroy throws), but destroying N WebViews inline
        // blocks the platform channel for the whole loop — posted teardown
        // lets the Flutter side continue immediately.
        val toDestroy = tabs.values.toList()
        tabs.clear()
        httpExceptions.clear()
        main.post { toDestroy.forEach { it.destroy() } }
        try {
            val tmp = WebView(ctx)
            tmp.clearCache(true)
            tmp.clearFormData()
            tmp.clearHistory()
            tmp.destroy()
        } catch (e: Exception) {
            // ignore
        }
        try {
            WebStorage.getInstance().deleteAllData()
            GeolocationPermissions.getInstance().clearAll()
            WebViewDatabase.getInstance(ctx).clearHttpAuthUsernamePassword()
        } catch (e: Exception) {
            // ignore
        }
        deleteIncognitoProfile()
        try {
            CookieManager.getInstance().removeAllCookies {
                CookieManager.getInstance().flush()
                done()
            }
        } catch (e: Exception) {
            done()
        }
    }

    fun openExternal(ctx: Context, tab: BrowserTab, url: String) {
        try {
            val intent = if (url.startsWith("intent:")) {
                Intent.parseUri(url, Intent.URI_INTENT_SCHEME).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                    component = null
                    selector = null
                }
            } else {
                Intent(Intent.ACTION_VIEW, Uri.parse(url))
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                ctx.startActivity(intent)
            } catch (e: ActivityNotFoundException) {
                val fallback = intent.getStringExtra("browser_fallback_url")
                if (!fallback.isNullOrEmpty() &&
                    (fallback.startsWith("https://") || fallback.startsWith("http://"))
                ) {
                    tab.load(fallback)
                } else {
                    emit("noApp", tab.id, mapOf("url" to url))
                }
            }
        } catch (e: Exception) {
            emit("noApp", tab.id, mapOf("url" to url))
        }
    }

    private fun share(ctx: Context, url: String, title: String) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, url)
            if (title.isNotEmpty()) putExtra(Intent.EXTRA_SUBJECT, title)
        }
        ctx.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /**
     * Feature 1: replaces a crashed tab with a brand-new BrowserTab (fresh
     * WebView) at the same URL ([url] comes from Dart, since the crashed
     * WebView can no longer answer), keeping id / privacy / desktop.
     * Fail-open: when anything goes wrong the old tab object is left in
     * place and Dart keeps showing the error card.
     */
    private fun recreateTab(id: Int, url: String): Map<String, Any?>? {
        val act = activity ?: return null
        return try {
            val old = tabs[id]
            val incognito = old?.incognito ?: false
            val desktop = old?.desktop ?: false
            old?.destroy()
            tabs.remove(id)
            val tab = BrowserTab(id, incognito, act, desktop)
            tabs[id] = tab
            if (url.isNotEmpty()) tab.load(url)
            tab.state()
        } catch (e: Exception) {
            android.util.Log.w("NeonBrowser", "recreateTab failed", e)
            null
        }
    }

    // ---- Feature 8: web apps on the home screen ----

    private fun shortcutSupported(act: MainActivity): Boolean = try {
        androidx.core.content.pm.ShortcutManagerCompat.isRequestPinShortcutSupported(act)
    } catch (e: Exception) {
        false
    }

    /**
     * Pins the site as a home-screen shortcut that opens WebAppActivity
     * (a chrome-less fullscreen WebView). Uses the site's own icon and name
     * (apple-touch-icon / icon link / favicon, then the Google favicon service
     * as a fallback) so the result looks like a real Chrome-style web app, not
     * a browser shortcut. Returns false (Dart then hides the menu item) when
     * the launcher doesn't support pinned shortcuts. Network work happens on a
     * background thread; the channel result fires when pinning is attempted.
     */
    private fun addToHomeScreen(act: MainActivity, url: String, title: String, result: MethodChannel.Result) {
        if (!url.startsWith("http")) {
            result.success(false)
            return
        }
        val host = try { Uri.parse(url).host ?: "" } catch (e: Exception) { "" }
        Thread {
            val icon = siteIcon(act, url, host)
            val name = title.ifEmpty { host.ifEmpty { "NeonBrowser" } }
            val ok = try {
                val intent = Intent(act, WebAppActivity::class.java)
                    .setAction(Intent.ACTION_VIEW)
                    .putExtra("url", url)
                val builder = androidx.core.content.pm.ShortcutInfoCompat.Builder(act, "webapp_$url")
                    .setShortLabel(name.take(30))
                    .setLongLabel(name.take(60))
                    .setIntent(intent)
                builder.setIcon(
                    if (icon != null) androidx.core.graphics.drawable.IconCompat.createWithBitmap(icon)
                    else androidx.core.graphics.drawable.IconCompat.createWithResource(act, R.mipmap.ic_launcher)
                )
                androidx.core.content.pm.ShortcutManagerCompat.requestPinShortcut(act, builder.build(), null)
            } catch (e: Exception) {
                android.util.Log.w("NeonBrowser", "pin shortcut failed", e)
                false
            }
            act.runOnUiThread { result.success(ok) }
        }.start()
    }

    /**
     * The site's own icon as a square ~192px bitmap, or null when nothing was
     * found/downloaded (the launcher icon is used then). Never throws.
     */
    private fun siteIcon(act: MainActivity, url: String, host: String): android.graphics.Bitmap? {
        return try {
            val candidates = mutableListOf<Pair<Int, String>>()
        // 1) icons declared in the page head (apple-touch-icon first — highest quality)
        try {
            val conn = java.net.URL(url).openConnection() as java.net.HttpURLConnection
            conn.connectTimeout = 6000; conn.readTimeout = 6000
            conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android) NeonBrowser")
            conn.instanceFollowRedirects = true
            if (conn.responseCode in 200..299) {
                val stream = conn.inputStream
                val head = ByteArray(262144)
                var off = 0
                while (off < head.size) {
                    val n = stream.read(head, off, head.size - off)
                    if (n < 0) break
                    off += n
                }
                stream.close()
                val html = String(head, 0, off, Charsets.UTF_8)
                val re = Regex(
                    "<link[^>]+rel=[\"'][^\"']*(apple-touch-icon|icon)[^\"']*[\"'][^>]*>",
                    RegexOption.IGNORE_CASE
                )
                for (m in re.findAll(html).take(8)) {
                    val tag = m.value
                    val href = Regex("href=[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)
                        .find(tag)?.groupValues?.get(1) ?: continue
                    // prefer apple-touch / large icons over tiny 16px ones
                    val prio = if (tag.contains("apple-touch", true)) 0
                        else if (tag.contains("192", true) || tag.contains("180", true)) 1 else 2
                    candidates.add(prio to absoluteUrl(url, href))
                }
                candidates.sortBy { it.first }
            }
            conn.disconnect()
        } catch (e: Exception) { }
        // 2) origin favicon.ico, 3) Google favicon service (always renders something)
        candidates.add(3 to "https://$host/favicon.ico")
        candidates.add(4 to "https://www.google.com/s2/favicons?domain=$host&sz=192")
        candidates.sortedBy { it.first }.forEach { (_, u) ->
            val bmp = downloadBitmap(u) ?: return@forEach
            if (bmp.width >= 48) return squareIcon(bmp)
        }
        null
        } catch (e: Exception) {
            null
        }
    }

    private fun absoluteUrl(base: String, href: String): String = try {
        java.net.URL(java.net.URL(base), href).toString()
    } catch (e: Exception) { href }

    private fun downloadBitmap(url: String): android.graphics.Bitmap? = try {
        val conn = java.net.URL(url).openConnection() as java.net.HttpURLConnection
        conn.connectTimeout = 6000; conn.readTimeout = 6000
        conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android) NeonBrowser")
        val bmp = if (conn.responseCode in 200..299) {
            android.graphics.BitmapFactory.decodeStream(conn.inputStream)
        } else null
        conn.disconnect()
        bmp
    } catch (e: Exception) { null }

    /** Squares [src] onto a white rounded canvas at 192px (icons with padding look right). */
    private fun squareIcon(src: android.graphics.Bitmap): android.graphics.Bitmap {
        val size = 192
        val out = android.graphics.Bitmap.createBitmap(size, size, android.graphics.Bitmap.Config.ARGB_8888)
        val c = android.graphics.Canvas(out)
        c.drawColor(android.graphics.Color.WHITE)
        val pad = if (src.width >= 96) 8 else 24
        val side = size - 2 * pad
        val scaled = android.graphics.Bitmap.createScaledBitmap(
            src, side, side, true
        )
        c.drawBitmap(scaled, pad.toFloat(), pad.toFloat(), null)
        return out
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Browser is not attached", null)
            return
        }
        val id = call.argument<Int>("id") ?: -1
        val tab = tabs[id]
        try {
            when (call.method) {
                "load" -> {
                    val url = call.argument<String>("url") ?: ""
                    tab?.load(url)
                    result.success(tab != null)
                }
                "loadInsecure" -> {
                    tab?.loadInsecure(call.argument<String>("url") ?: "")
                    result.success(tab != null)
                }
                "reload" -> { tab?.webView?.reload(); result.success(null) }
                "stop" -> { tab?.webView?.stopLoading(); result.success(null) }
                "goBack" -> {
                    val wv = tab?.webView
                    if (wv != null && wv.canGoBack()) { wv.goBack(); result.success(true) } else result.success(false)
                }
                "goForward" -> {
                    val wv = tab?.webView
                    if (wv != null && wv.canGoForward()) { wv.goForward(); result.success(true) } else result.success(false)
                }
                "state" -> result.success(tab?.state())
                "close" -> { closeTab(id); result.success(null) }
                "closeAll" -> {
                    // v1.2-verify: like clearAllData — detach first, then
                    // posted teardown so the handler doesn't block the
                    // channel destroying every WebView serially.
                    val toDestroy = tabs.keys.toList().mapNotNull { tabs.remove(it) }
                    main.post { toDestroy.forEach { it.destroy() } }
                    if (tabs.values.none { it.incognito }) {
                        main.postDelayed(
                            { if (tabs.values.none { it.incognito }) deleteIncognitoProfile() },
                            600
                        )
                    }
                    result.success(null)
                }
                "find" -> {
                    val q = call.argument<String>("query") ?: ""
                    if (q.isEmpty()) tab?.webView?.clearMatches() else tab?.webView?.findAllAsync(q)
                    result.success(null)
                }
                "findNext" -> {
                    tab?.webView?.findNext(call.argument<Boolean>("forward") ?: true)
                    result.success(null)
                }
                "clearFind" -> { tab?.webView?.clearMatches(); result.success(null) }
                "setDesktop" -> {
                    tab?.setDesktop(call.argument<Boolean>("on") ?: false)
                    result.success(null)
                }
                "reader" -> {
                    val wv = tab?.webView
                    if (wv == null) result.success(null)
                    else wv.evaluateJavascript(Scripts.READER) { value -> result.success(value) }
                }
                "eruda" -> {
                    val wv = tab?.webView
                    if (wv == null) result.success(false)
                    else wv.evaluateJavascript(Scripts.ERUDA) { result.success(true) }
                }
                "snapshot" -> result.success(tab?.snapshot())
                "share" -> {
                    share(act, call.argument<String>("url") ?: "", call.argument<String>("title") ?: "")
                    result.success(true)
                }
                "openExternal" -> {
                    val url = call.argument<String>("url") ?: ""
                    val t = tab
                    if (t != null) openExternal(act, t, url)
                    result.success(null)
                }
                "applySettings" -> {
                    prefs?.let { BrowserConfig.load(it) }
                    WebView.setWebContentsDebuggingEnabled(BrowserConfig.devTools)
                    DohProxy.apply()
                    tabs.values.forEach { it.applySettings() }
                    result.success(null)
                }
                "clearAll" -> {
                    blockedTotal.set(0)
                    persistTotal()
                    clearAllData(act) { main.post { result.success(true) } }
                }
                "exitFullscreen" -> result.success(tabs.values.any { it.exitFullscreen() })
                "blockedTotal" -> result.success(blockedTotal.get())
                "warm" -> {
                    Speed.warm(call.argument<String>("url") ?: "", call.argument<Boolean>("prefetch") == true)
                    result.success(null)
                }
                "blocklistSize" -> result.success(TrackerBlocker.size)
                "blocklistInfo" -> result.success(
                    mapOf(
                        "size" to TrackerBlocker.size,
                        "lastUpdate" to TrackerBlocker.lastUpdate
                    )
                )
                // Feature 1: rebuild a crashed tab's WebView at the same URL
                // (Dart passes the URL it kept for the tab).
                "recreate" -> result.success(
                    recreateTab(id, call.argument<String>("url") ?: "")
                )
                // Feature 8: pin the current site as a home-screen web app.
                "shortcutSupported" -> result.success(shortcutSupported(act))
                "addToHomeScreen" ->
                    addToHomeScreen(
                        act,
                        call.argument<String>("url") ?: "",
                        call.argument<String>("title") ?: "",
                        result
                    )
                "privateSupported" -> result.success(privateProfilesSupported)
                "darkeningSupported" -> result.success(
                    WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)
                )
                "engineVersion" -> result.success(WebViewInfo.version(act))
                "downloads" -> Thread {
                    // v1.2-verify: fail-open so the Future always completes.
                    val list = try { Downloads.list(act) } catch (e: Exception) {
                        android.util.Log.w("NeonBrowser", "downloads list failed", e)
                        emptyList<Map<String, Any?>>()
                    }
                    main.post { result.success(list) }
                }.start()
                "openDownload" -> result.success(Downloads.open(act, dlId(call)))
                "removeDownload" -> result.success(Downloads.remove(act, dlId(call)))
                "pauseDownload" -> result.success(Downloads.pause(act, dlId(call)))
                "resumeDownload" -> result.success(Downloads.resume(act, dlId(call)))
                "cancelDownload" -> result.success(Downloads.cancel(act, dlId(call)))
                "download" -> {
                    val url = call.argument<String>("url") ?: ""
                    act.askNotificationPermission()
                    val name = Downloads.start(
                        act, url, tab?.webView?.settings?.userAgentString, null, null,
                        tab?.cookieManager, tab?.incognito ?: false
                    )
                    if (name != null) emit("download", id, mapOf("name" to name))
                    else emit("downloadFailed", id, mapOf("url" to url))
                    result.success(name != null)
                }
                "moveToBack" -> result.success(act.moveTaskToBack(true))
                "openDefaultApps" -> {
                    try {
                        act.startActivity(Intent(android.provider.Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS))
                    } catch (e: Exception) {
                        // Some ROMs have no such screen.
                    }
                    result.success(null)
                }
                "vpnStart" -> act.startTrackerVpn(result)
                "vpnStop" -> {
                    TrackerVpnService.stop(act)
                    result.success(true)
                }
                "vpnStatus" -> result.success(
                    mapOf(
                        "running" to TrackerVpnService.running,
                        "blocked" to TrackerVpnService.blocked.get(),
                        "forwarded" to TrackerVpnService.forwarded.get(),
                        "prepared" to (VpnService.prepare(act) == null)
                    )
                )
                // ---- Neon Extensions ----
                "usInstall" -> {
                    val sid = call.argument<String>("scriptId") ?: ""
                    val url = call.argument<String>("url") ?: ""
                    Thread {
                        val r = UserScripts.install(act, sid, url)
                        main.post { result.success(r) }
                    }.start()
                }
                "usRemove" -> {
                    UserScripts.remove(act, call.argument<String>("scriptId") ?: "")
                    result.success(true)
                }
                // v1.2-verify: worker threads must ALWAYS answer the Flutter
                // side — a thrown exception used to swallow the reply and
                // hang the Future forever. Fail-open with an empty answer.
                "usStatus" -> Thread {
                    val st = try { UserScripts.status(act) } catch (e: Exception) {
                        android.util.Log.w("NeonBrowser", "usStatus failed", e)
                        emptyMap<String, Any?>()
                    }
                    main.post { result.success(st) }
                }.start()
                "usCommands" -> result.success(tab?.commandsList() ?: emptyList<Map<String, String>>())
                "usRun" -> {
                    tab?.runCommand(call.argument<String>("key") ?: "")
                    result.success(null)
                }
                // ---- Page translation ----
                "translate" -> result.success(
                    tab?.translate(
                        call.argument<String>("target") ?: "",
                        call.argument<Boolean>("manual") == true
                    ) ?: false
                )
                "translateRestore" -> { tab?.showOriginal(); result.success(null) }
                // ---- Passwords ----
                // Vault decryption + file reads stay off the UI thread.
                // v1.2-verify: try/catch so the reply always arrives.
                "pwList" -> Thread {
                    val list = try { Passwords.list(act) } catch (e: Exception) {
                        android.util.Log.w("NeonBrowser", "pwList failed", e)
                        emptyList<Map<String, Any?>>()
                    }
                    main.post { result.success(list) }
                }.start()
                "pwReveal" -> Thread {
                    val pw = try { Passwords.reveal(act, credId(call)) } catch (e: Exception) {
                        android.util.Log.w("NeonBrowser", "pwReveal failed", e)
                        null
                    }
                    main.post { result.success(pw) }
                }.start()
                "pwCopy" -> result.success(Passwords.copy(act, credId(call)))
                "pwAuthValid" -> result.success(Passwords.authValid())
                "pwUpdate" -> result.success(
                    Passwords.update(
                        act, credId(call), call.argument<String>("username") ?: "",
                        call.argument<String>("password")
                    )
                )
                "pwDelete" -> result.success(Passwords.delete(act, credId(call)))
                "pwSaveOffered" -> result.success(tab?.saveOffered() ?: false)
                "pwDismissOffered" -> { tab?.dismissOffered(); result.success(null) }
                "pwFill" -> result.success(tab?.fill(credId(call)) ?: false)
                "deviceAuth" -> act.deviceAuth(call.argument<String>("title") ?: "", result)
                "initialUrl" -> {
                    val u = act.takeInitialUrl()
                    result.success(u)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("ERROR", e.message, null)
        }
    }
}

private fun dlId(call: MethodCall): Long = (call.argument<Number>("downloadId") ?: 0).toLong()
private fun credId(call: MethodCall): Long = (call.argument<Number>("credId") ?: 0).toLong()

/** Version of the Chromium engine (Android System WebView) in use. */
object WebViewInfo {
    fun version(ctx: Context): String {
        return try {
            val pkg = androidx.webkit.WebViewCompat.getCurrentWebViewPackage(ctx)
            if (pkg != null) "${pkg.packageName} ${pkg.versionName}" else ""
        } catch (e: Exception) {
            ""
        }
    }
}

/**
 * Shows tab [creationParams.tabId]'s WebView. The WebView outlives the
 * platform view: on dispose it is only detached, so switching tabs keeps
 * each page, its scroll position and history.
 */
class NeonWebViewFactory(private val activity: MainActivity) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val tabId = (params?.get("tabId") as? Number)?.toInt() ?: -1
        val incognito = params?.get("incognito") as? Boolean ?: false
        val desktop = params?.get("desktop") as? Boolean ?: false
        val url = params?.get("url") as? String
        val tab = Browser.getOrCreate(activity, tabId, incognito, url, desktop)
        tab.detach()
        tab.ownerViewId = viewId
        return object : PlatformView {
            override fun getView(): View = tab.webView
            override fun dispose() {
                if (tab.ownerViewId == viewId) {
                    tab.detach()
                    tab.ownerViewId = -1
                }
            }
        }
    }
}
