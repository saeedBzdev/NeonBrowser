package com.saeedbz.neonbrowser

import android.net.Uri
import android.util.Log

/**
 * YouTube compatibility mode (1.0.3+9).
 *
 * YouTube's player plays reliably only for a client that looks like an
 * ordinary, unmodified browser. Most likely cause of "Video unavailable"
 * (seen on a device, not reproducible on the CI emulator, which gets the
 * bot wall): the browser's privacy layer altered YouTube pages. The
 * tracker blocker answered googleads.g.doubleclick.net/pagead/id with an
 * empty 200 response (a CORS failure the page sees, i.e. YouTube's
 * ad-block signal), and the Chrome-like UA did not match WebView's client
 * hints (fixed in +8 alone, which was not enough).
 *
 * In compatibility mode a tab behaves like a stock WebView for the whole
 * page: shouldInterceptRequest returns null for every request (no tracker
 * blocking, no Speed-mode skipping, no DoH interception), third-party
 * cookies are allowed for that tab, the stock WebView UA is used, the app
 * injects none of its own scripts (password watcher, page-fit probe,
 * anti-fingerprint). Neon Extensions the user switched on still run. Every
 * other site is unchanged.
 */
object SiteCompat {
    private const val TAG = "NeonCompat"

    /** Main-frame sites that switch a tab into compatibility mode. */
    private val PAGE_SITES = listOf(
        "youtube.com", "youtu.be", "youtube-nocookie.com", "youtubekids.com"
    )

    /** Hosts that belong to YouTube's player / media / API stack. */
    private val MEDIA_SITES = PAGE_SITES + listOf(
        "googlevideo.com", "ytimg.com", "ggpht.com",
        "youtubei.googleapis.com", "youtube.googleapis.com"
    )

    private fun clean(host: String?): String? =
        host?.lowercase()?.trimEnd('.')?.takeIf { it.isNotEmpty() }

    private fun matches(host: String?, list: List<String>): Boolean {
        val h = clean(host) ?: return false
        return list.any { h == it || h.endsWith(".$it") }
    }

    fun hostOf(url: String?): String? {
        if (url.isNullOrEmpty()) return null
        return try {
            clean(Uri.parse(url).host)
        } catch (e: Exception) {
            Log.w(TAG, "bad url", e)
            null
        }
    }

    /** True when a page (main frame) on [host] runs in compatibility mode. */
    fun isCompatPage(host: String?): Boolean = matches(host, PAGE_SITES)

    fun isCompatUrl(url: String?): Boolean = isCompatPage(hostOf(url))

    /** True for YouTube's own page, media and API hosts. */
    fun isYouTubeHost(host: String?): Boolean = matches(host, MEDIA_SITES)

    /**
     * True when a subresource must not be touched: the page is a YouTube
     * page, the request itself goes to YouTube, or it comes from a YouTube
     * frame embedded in another site (its Referer is a YouTube page).
     */
    fun leaveAlone(pageHost: String?, host: String?, headers: Map<String, String>?): Boolean {
        if (isCompatPage(pageHost) || isYouTubeHost(host)) return true
        val ref = headers?.entries?.firstOrNull { it.key.equals("Referer", ignoreCase = true) }?.value
        return ref != null && isCompatUrl(ref)
    }

    /** JS guard: the wrapped app script does nothing on YouTube pages. */
    fun guardScript(code: String): String =
        "(function(){var h=(location.hostname||'').toLowerCase();" +
            "if(/(^|\\.)(youtube\\.com|youtu\\.be|youtube-nocookie\\.com|youtubekids\\.com)$/.test(h))return;\n" +
            code + "\n})();"
}
