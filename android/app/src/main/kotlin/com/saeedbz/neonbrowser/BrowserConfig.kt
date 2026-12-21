package com.saeedbz.neonbrowser

import android.content.SharedPreferences
import org.json.JSONArray

/**
 * Native view of the privacy settings. Dart writes them into the shared
 * "neon_browser_settings" preferences (same keys, same defaults as
 * lib/main.dart AppSettings) and calls `applySettings`, which reloads them
 * here. Fields are volatile because shouldInterceptRequest reads them on
 * WebView's IO threads.
 */
object BrowserConfig {
    const val PREFS = "neon_browser_settings"

    @Volatile var blockTrackers = true
    @Volatile var httpsOnly = true
    @Volatile var doh = false
    @Volatile var antiFingerprint = false
    @Volatile var webDark = false
    @Volatile var devTools = false
    @Volatile var blockThirdPartyCookies = true
    @Volatile var javascript = true
    @Volatile var passwords = true
    /** Skip third-party web fonts / social widgets, warm connections. */
    @Volatile var speedMode = true
    /** DoH provider id (see Doh.PROVIDERS) and the user's own URL for "custom". */
    @Volatile var dohProvider = "quad9"
    @Volatile var dohCustom = ""
    /** Page hosts where tracker blocking is switched off by the user. */
    @Volatile var allowlist: Set<String> = emptySet()
    /** Neon Extensions switched on (catalog ids, see UserScripts.kt). */
    @Volatile var userScripts: Set<String> = emptySet()

    fun load(prefs: SharedPreferences) {
        blockTrackers = prefs.getBoolean("blockTrackers", true)
        httpsOnly = prefs.getBoolean("httpsOnly", true)
        doh = prefs.getBoolean("doh", false)
        antiFingerprint = prefs.getBoolean("antiFingerprint", false)
        webDark = prefs.getBoolean("webDark", false)
        devTools = prefs.getBoolean("devTools", false)
        blockThirdPartyCookies = prefs.getBoolean("blockThirdPartyCookies", true)
        javascript = prefs.getBoolean("javascript", true)
        passwords = prefs.getBoolean("savePasswords", true)
        speedMode = prefs.getBoolean("speedMode", true)
        dohProvider = prefs.getString("dohProvider", "quad9") ?: "quad9"
        dohCustom = prefs.getString("dohCustom", "") ?: ""
        allowlist = parseList(prefs.getString("siteAllowlist", null))
        userScripts = parseList(prefs.getString("userScriptsEnabled", null))
    }

    private fun parseList(raw: String?): Set<String> {
        if (raw.isNullOrEmpty()) return emptySet()
        return try {
            val arr = JSONArray(raw)
            val out = HashSet<String>(arr.length())
            for (i in 0 until arr.length()) {
                val v = arr.optString(i).trim().lowercase()
                if (v.isNotEmpty()) out.add(v)
            }
            out
        } catch (e: Exception) {
            emptySet()
        }
    }
}
