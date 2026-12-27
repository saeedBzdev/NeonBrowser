package com.saeedbz.neonbrowser

import android.content.Context
import java.io.File

/**
 * Tracker / ad domain matcher. The bundled list (assets/blocklist.txt,
 * ~98k domains) is generated from the domain-only rules (`||domain^`) of
 * EasyList and EasyPrivacy. A host is blocked when it, or any parent
 * domain of it, is on the list. Used by the in-browser request blocker
 * and by the App Tracking Protection VPN.
 *
 * 1.1.0: the list auto-updates at most once per 7 days from a well-known
 * upstream list (hagezi dns-blocklists tier1, plain domain lines — same
 * format as the bundled asset). The download is atomic (tmp + rename) and
 * size-capped; on any failure the last good list (updated file, else the
 * bundled asset) keeps blocking — the browser never depends on the update
 * succeeding.
 */
object TrackerBlocker {
    @Volatile private var domains: Set<String> = emptySet()
    @Volatile var loaded = false
        private set
    /** When the update list was last fetched successfully (0 = never). */
    @Volatile var lastUpdate = 0L
        private set

    val size: Int get() = domains.size

    private const val LIST_URL =
        "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/domains/tier1.txt"
    private const val MAX_BYTES = 8L * 1024 * 1024
    private const val WEEK_MS = 7L * 24 * 60 * 60 * 1000
    private const val PREF_LAST = "native_blocklistLastUpdate"
    private const val PREF_SIZE = "native_blocklistSize"

    fun load(context: Context) {
        if (loaded) return
        synchronized(this) {
            if (loaded) return
            val ctx = context.applicationContext
            domains = readList(updatedFile(ctx)) ?: readAsset(ctx) ?: emptySet()
            lastUpdate = prefs(ctx).getLong(PREF_LAST, 0L)
            loaded = true
        }
    }

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(BrowserConfig.PREFS, Context.MODE_PRIVATE)

    private fun updatedFile(ctx: Context) = File(ctx.filesDir, "blocklist_updated.txt")

    private fun readAsset(ctx: Context): Set<String>? = try {
        val set = HashSet<String>(131072)
        ctx.assets.open("blocklist.txt").bufferedReader().useLines { lines ->
            lines.forEach { raw ->
                val line = raw.trim()
                if (line.isNotEmpty() && !line.startsWith("#")) {
                    set.add(line.lowercase())
                }
            }
        }
        set
    } catch (e: Exception) {
        // Missing asset: nothing is blocked, the browser still works.
        null
    }

    private fun readFile(f: File): Set<String>? = try {
        if (!f.exists()) null
        else {
            val set = HashSet<String>(131072)
            f.bufferedReader().useLines { lines ->
                lines.forEach { raw ->
                    val line = raw.trim()
                    if (line.isNotEmpty() && !line.startsWith("#")) {
                        set.add(line.lowercase())
                    }
                }
            }
            if (set.size < 1000) null else set // a truncated download is not a list
        }
    } catch (e: Exception) {
        null
    }

    /** A fresh list, or null when the file is missing / broken. */
    private fun readList(f: File): Set<String>? = readFile(f)

    /**
     * Called on app open (Browser.attach, background thread): refreshes the
     * list at most once per 7 days. Downloads to a tmp file, parses it, and
     * only then swaps it in and renames — the current list is never lost.
     */
    fun checkForUpdate(ctx: Context) {
        val app = ctx.applicationContext
        val p = prefs(app)
        val now = System.currentTimeMillis()
        if (now - p.getLong(PREF_LAST, 0L) < WEEK_MS) return
        val tmp = File(app.cacheDir, "blocklist_tmp.txt")
        try {
            var conn = java.net.URL(LIST_URL).openConnection() as java.net.HttpURLConnection
            conn.connectTimeout = 15_000
            conn.readTimeout = 20_000
            conn.instanceFollowRedirects = true
            var redirects = 0
            while (conn.responseCode in 300..399 && redirects < 4) {
                val loc = conn.getHeaderField("Location") ?: break
                conn.disconnect()
                conn = java.net.URL(loc).openConnection() as java.net.HttpURLConnection
                conn.connectTimeout = 15_000
                conn.readTimeout = 20_000
                redirects++
            }
            if (conn.responseCode != 200) throw java.io.IOException("HTTP ${conn.responseCode}")
            conn.inputStream.use { input ->
                tmp.outputStream().use { out ->
                    val buf = ByteArray(32 * 1024)
                    var total = 0
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_BYTES) throw java.io.IOException("list too large")
                        out.write(buf, 0, n)
                    }
                    if (total < 1024) throw java.io.IOException("list too small")
                }
            }
            val fresh = readFile(tmp) ?: throw java.io.IOException("unparseable list")
            // Atomic swap: write a temp name in filesDir, then rename.
            val target = updatedFile(app)
            val staged = File(app.filesDir, "blocklist_stage.txt")
            tmp.copyTo(staged, overwrite = true)
            tmp.delete()
            if (!staged.renameTo(target)) {
                staged.copyTo(target, overwrite = true)
                staged.delete()
            }
            domains = fresh
            lastUpdate = now
            p.edit().putLong(PREF_LAST, now).putLong(PREF_SIZE, fresh.size.toLong()).apply()
        } catch (e: Exception) {
            // Keep the last good list (bundled or previous). Try again next open.
            try { tmp.delete() } catch (_: Exception) {}
            // Remember a failed attempt for an hour so one bad open does not
            // hammer the endpoint from every tab-open path.
            p.edit().putLong(PREF_LAST, now - WEEK_MS + 60 * 60 * 1000).apply()
        }
    }

    fun isBlocked(host: String): Boolean {
        val d = domains
        if (d.isEmpty()) return false
        var h = host.trim().trimEnd('.').lowercase()
        while (h.isNotEmpty()) {
            if (d.contains(h)) return true
            val dot = h.indexOf('.')
            if (dot < 0) return false
            h = h.substring(dot + 1)
            if (!h.contains('.')) return false // never match a bare TLD
        }
        return false
    }

    /** Rough registrable domain ("news.bbc.co.uk" -> "bbc.co.uk"). */
    fun siteOf(host: String): String {
        val parts = host.trimEnd('.').lowercase().split('.')
        if (parts.size <= 2) return parts.joinToString(".")
        val sld = parts[parts.size - 2]
        val take = if (parts.last().length == 2 && sld.length <= 3) 3 else 2
        return parts.takeLast(take).joinToString(".")
    }

    fun sameSite(a: String, b: String): Boolean =
        a.isNotEmpty() && b.isNotEmpty() && siteOf(a) == siteOf(b)
}
