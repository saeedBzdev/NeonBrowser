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
    /** DoH provider id (see Doh.PROVIDERS) and the user's own URL for "custom".
     *  The custom URL/token is decrypted from Keystore-encrypted prefs by
     *  [load] (see Crypto.kt); the plaintext never sits in SharedPreferences. */
    @Volatile var dohProvider = "quad9"
    @Volatile var dohCustom = ""
    /** Page hosts where tracker blocking is switched off by the user. */
    @Volatile var allowlist: Set<String> = emptySet()
    /**
     * Per-site overrides keyed by host (feature 7): the JSON string written
     * by the "Site settings" sheet ({host: {js, cookies, desktop, translate}}),
     * values true / false; a missing key inherits the global setting.
     */
    @Volatile var siteSettings: Map<String, Map<String, Boolean>> = emptyMap()

    /** Effective per-site value for [host], or null to inherit the global one. */
    fun siteValue(host: String, key: String): Boolean? {
        if (host.isEmpty()) return null
        val bare = host.removePrefix("www.")
        val v = siteSettings[host]?.get(key) ?: siteSettings[bare]?.get(key)
        return v
    }
    /** Neon Extensions switched on (catalog ids, see UserScripts.kt). */
    @Volatile var userScripts: Set<String> = emptySet()
    @Volatile var translateOffer = true
    /** Languages (base codes) the user chose to always translate. */
    @Volatile var translateAlways: Set<String> = emptySet()
    /** Hosts (without "www.") never offered a translation; no sample is sent. */
    @Volatile var translateNeverSites: Set<String> = emptySet()

    /** Page text zoom (percent, 50–200; 100 = default). lib/main.dart AppSettings. */
    @Volatile var textZoom = 100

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
        // The custom DoH URL / token is kept Keystore-encrypted at rest
        // (feature 4). One-time migration: encrypt a legacy plaintext value
        // and wipe it; if decryption fails, fail open to no custom URL (the
        // preset provider from dohProvider still applies).
        var custom = ""
        var blob = prefs.getString("dohCustomEnc", null)
        if (blob == null) {
            val legacy = prefs.getString("dohCustom", null)
            if (!legacy.isNullOrEmpty()) {
                Crypto.encrypt(legacy)?.let {
                    blob = it
                    prefs.edit().putString("dohCustomEnc", it).remove("dohCustom").apply()
                }
            }
        }
        if (blob != null) {
            custom = try { Crypto.decrypt(blob) ?: "" } catch (e: Exception) { "" }
        }
        dohCustom = custom
        allowlist = parseList(prefs.getString("siteAllowlist", null))
        siteSettings = parseSettings(prefs.getString("siteSettings", null))
        userScripts = parseList(prefs.getString("userScriptsEnabled", null))
        translateOffer = prefs.getBoolean("translateOffer", true)
        translateAlways = parseList(prefs.getString("translateAlways", null))
        translateNeverSites = parseList(prefs.getString("translateNeverSites", null))
        textZoom = (prefs.getInt("textZoom", 100)).coerceIn(50, 200)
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

    /** {host: {js: true, cookies: false, ...}} from the site-settings JSON. */
    private fun parseSettings(raw: String?): Map<String, Map<String, Boolean>> {
        if (raw.isNullOrEmpty()) return emptyMap()
        return try {
            val root = org.json.JSONObject(raw)
            val out = HashMap<String, Map<String, Boolean>>()
            val keys = root.keys()
            while (keys.hasNext()) {
                val host = keys.next().trim().lowercase()
                val obj = root.optJSONObject(host) ?: continue
                val vals = HashMap<String, Boolean>()
                for (k in listOf("js", "cookies", "desktop", "translate")) {
                    if (obj.has(k)) vals[k] = obj.getBoolean(k)
                }
                if (vals.isNotEmpty()) out[host] = vals
            }
            out
        } catch (e: Exception) {
            emptyMap()
        }
    }
}
