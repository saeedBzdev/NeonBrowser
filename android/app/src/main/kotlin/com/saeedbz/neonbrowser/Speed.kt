package com.saeedbz.neonbrowser

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import android.view.ContextThemeWrapper
import android.webkit.WebView
import androidx.webkit.PrefetchException
import androidx.webkit.Profile
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewFeature
import androidx.webkit.WebViewOutcomeReceiver
import java.net.InetAddress

/**
 * Small speed helpers:
 * - [warm]: while the user types, warm the DNS (DoH cache or system) for
 *   the top suggestion and, where the WebView supports it, preconnect /
 *   prefetch it through Chromium's own network stack.
 * - a spare WebView created when the app is idle, taken by the next new
 *   (non-private) tab so it opens without the WebView start-up cost.
 * - [isHeavy]: third-party web fonts and social widgets skipped in
 *   "Speed mode" (icon fonts are never blocked).
 */
object Speed {
    private val main = Handler(Looper.getMainLooper())
    private var lastWarm = ""
    private var lastPrefetch = ""

    private fun defaultProfile(): Profile? = try {
        if (Browser.privateProfilesSupported) {
            ProfileStore.getInstance().getProfile(Profile.DEFAULT_PROFILE_NAME)
        } else {
            null
        }
    } catch (e: Exception) {
        null
    }

    /** Warm the connection to [url] (main thread). [prefetch]: fetch the page too. */
    @androidx.annotation.OptIn(
        markerClass = [Profile.ExperimentalPreconnect::class, Profile.ExperimentalUrlPrefetch::class]
    )
    fun warm(url: String, prefetch: Boolean) {
        if (!BrowserConfig.speedMode) return
        if (!url.startsWith("https://") && !url.startsWith("http://")) return
        val host = try { android.net.Uri.parse(url).host } catch (e: Exception) { null } ?: return
        if (host != lastWarm) {
            lastWarm = host
            Thread {
                try {
                    if (BrowserConfig.doh) Doh.lookup(host) else InetAddress.getAllByName(host)
                } catch (_: Exception) {
                }
            }.start()
            try {
                if (WebViewFeature.isFeatureSupported(WebViewFeature.PRECONNECT)) {
                    defaultProfile()?.preconnect("${url.substringBefore("://")}://$host/")
                }
            } catch (_: Throwable) {
            }
        }
        if (!prefetch || url == lastPrefetch) return
        // Compatibility mode: YouTube pages are never prefetched (a prefetch
        // is a request with different headers than the tab's own load).
        if (SiteCompat.isCompatPage(host)) return
        try {
            if (WebViewFeature.isFeatureSupported(WebViewFeature.PROFILE_URL_PREFETCH)) {
                val profile = defaultProfile() ?: return
                lastPrefetch = url
                profile.prefetchUrlAsync(url, android.os.CancellationSignal(), { it.run() },
                    object : WebViewOutcomeReceiver<Void?, PrefetchException> {
                        override fun onResult(result: Void?) {}
                        override fun onError(error: PrefetchException) {}
                    })
            }
        } catch (_: Throwable) {
        }
    }

    // ---- Spare WebView for the next tab ----

    private var spare: WebView? = null
    private var spareDark = false
    private var spareContext: Context? = null

    /** A ready WebView for a normal tab with this theme, or null. */
    fun takeSpare(context: Context, dark: Boolean): WebView? {
        val w = spare ?: return null
        spare = null
        if (spareDark != dark || spareContext !== context) {
            w.destroy()
            return null
        }
        return w
    }

    /** Builds a new spare a moment after the UI is idle. */
    fun scheduleSpare(act: MainActivity) {
        main.removeCallbacksAndMessages(SPARE_TOKEN)
        main.postAtTime({
            if (spare != null || act.isFinishing || act.isDestroyed) return@postAtTime
            Looper.myQueue().addIdleHandler {
                if (spare == null && !act.isFinishing && !act.isDestroyed) {
                    try {
                        val dark = BrowserConfig.webDark
                        val theme = if (dark) R.style.WebDark else R.style.WebLight
                        spare = WebView(ContextThemeWrapper(act, theme))
                        spareDark = dark
                        spareContext = act
                    } catch (_: Exception) {
                    }
                }
                false
            }
        }, SPARE_TOKEN, android.os.SystemClock.uptimeMillis() + 1500)
    }

    fun dropSpare() {
        main.removeCallbacksAndMessages(SPARE_TOKEN)
        spare?.destroy()
        spare = null
        spareContext = null
    }

    private val SPARE_TOKEN = Any()

    // ---- Network state for the cache mode ----

    fun online(context: Context): Boolean = try {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val caps = cm.getNetworkCapabilities(cm.activeNetwork)
        caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    } catch (e: Exception) {
        true
    }

    // ---- Speed mode ----

    private val heavyHosts = setOf(
        // Web fonts
        "fonts.googleapis.com", "fonts.gstatic.com", "use.typekit.net", "p.typekit.net",
        "fast.fonts.net", "fonts.bunny.net", "cloud.typography.com",
        // Social widgets / share buttons
        "platform.twitter.com", "syndication.twitter.com", "connect.facebook.net",
        "platform.linkedin.com", "assets.pinterest.com", "widgets.pinterest.com",
        "platform.instagram.com", "s7.addthis.com", "platform-api.sharethis.com",
        "buttons-config.sharethis.com", "widgets.outbrain.com", "cdn.taboola.com",
    )

    /** Site families that host their own fonts on these CDNs. */
    private val ownFonts = listOf("google.", "youtube.", "gstatic.", "blogger.", "android.")

    fun isHeavy(host: String, path: String, pageHost: String): Boolean {
        if (!heavyHosts.contains(host)) return false
        if (ownFonts.any { pageHost.contains(it) }) return false
        val p = path.lowercase()
        // Icon fonts carry UI glyphs: blocking them would break sites.
        if (p.contains("icon") || p.contains("material") || p.contains("symbol")) return false
        return true
    }
}
