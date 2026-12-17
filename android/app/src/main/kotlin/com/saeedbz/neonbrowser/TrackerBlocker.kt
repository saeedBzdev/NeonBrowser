package com.saeedbz.neonbrowser

import android.content.Context

/**
 * Tracker / ad domain matcher. The list (assets/blocklist.txt, ~98k
 * domains) is generated from the domain-only rules (`||domain^`) of
 * EasyList and EasyPrivacy. A host is blocked when it, or any parent
 * domain of it, is on the list. Used by the in-browser request blocker
 * and by the App Tracking Protection VPN.
 */
object TrackerBlocker {
    @Volatile private var domains: Set<String> = emptySet()
    @Volatile var loaded = false
        private set

    val size: Int get() = domains.size

    fun load(context: Context) {
        if (loaded) return
        synchronized(this) {
            if (loaded) return
            val set = HashSet<String>(131072)
            try {
                context.applicationContext.assets.open("blocklist.txt")
                    .bufferedReader().useLines { lines ->
                        lines.forEach { raw ->
                            val line = raw.trim()
                            if (line.isNotEmpty() && !line.startsWith("#")) {
                                set.add(line.lowercase())
                            }
                        }
                    }
            } catch (e: Exception) {
                // Missing asset: nothing is blocked, the browser still works.
            }
            domains = set
            loaded = true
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
