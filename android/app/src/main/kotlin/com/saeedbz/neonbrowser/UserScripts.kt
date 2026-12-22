package com.saeedbz.neonbrowser

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

/**
 * Neon Extensions: Greasy Fork userscripts the user switched on.
 *
 * No third-party code ships with the app. When a script is switched on its
 * `.user.js` is downloaded from Greasy Fork (plus every `@require`), the
 * metadata block is parsed and both are cached in app storage
 * (`files/userscripts/<id>.*`). Cached copies are refreshed about once a
 * week. Each tab injects the enabled scripts through [wrap]: a small
 * wrapper that checks @match / @include / @exclude in the page itself,
 * waits for the script's @run-at, and hands it a GM_* compatibility layer
 * talking to [BrowserTab]'s token-protected JavaScript bridge.
 */
object UserScripts {
    class Meta(
        val name: String,
        val namespace: String,
        val version: String,
        val description: String,
        val matches: List<String>,
        val includes: List<String>,
        val excludes: List<String>,
        val excludeMatches: List<String>,
        val requires: List<String>,
        /** `@resource name url` pairs (1.0.4). */
        val resources: List<Pair<String, String>>,
        val grants: List<String>,
        val runAt: String,
        val noframes: Boolean,
        val raw: String
    )

    /**
     * [resources] is a JSON object `{name: {m: mime, b: base64}}` of the
     * script's downloaded `@resource` files ("{}" when it has none).
     */
    class Script(
        val id: String,
        val meta: Meta,
        val source: String,
        val updated: Long,
        val resources: String = "{}"
    )

    private const val REFRESH_MS = 7L * 24 * 60 * 60 * 1000
    private const val MAX_SIZE = 4 * 1024 * 1024
    /** @resource limits: they are inlined into every page the script runs on. */
    private const val MAX_RESOURCE = 1024 * 1024
    private const val MAX_RESOURCES_TOTAL = 3 * 1024 * 1024
    private const val TAG = "NeonUserScripts"
    private val cache = ConcurrentHashMap<String, Script>()

    /** Worker threads for GM_xmlhttpRequest and byte downloads. */
    val io: java.util.concurrent.ExecutorService = java.util.concurrent.Executors.newFixedThreadPool(4)

    private fun dir(ctx: Context): File = File(ctx.filesDir, "userscripts").also { if (!it.exists()) it.mkdirs() }
    private fun safeId(id: String): String = id.replace(Regex("[^A-Za-z0-9_-]"), "_")
    private fun codeFile(ctx: Context, id: String) = File(dir(ctx), "${safeId(id)}.user.js")
    private fun reqFile(ctx: Context, id: String) = File(dir(ctx), "${safeId(id)}.req.js")
    private fun infoFile(ctx: Context, id: String) = File(dir(ctx), "${safeId(id)}.json")
    private fun resFile(ctx: Context, id: String) = File(dir(ctx), "${safeId(id)}.res.json")

    // ---- Metadata ----

    fun parseMeta(code: String): Meta? {
        val start = code.indexOf("==UserScript==")
        val end = code.indexOf("==/UserScript==")
        if (start < 0 || end < 0 || end < start) return null
        val block = code.substring(start, end)
        val tags = HashMap<String, MutableList<String>>()
        val re = Regex("^\\s*//\\s*@([\\w:.-]+)(?:\\s+(.*))?$")
        block.lines().forEach { line ->
            val m = re.find(line) ?: return@forEach
            val key = m.groupValues[1]
            val value = m.groupValues.getOrElse(2) { "" }.trim()
            tags.getOrPut(key) { ArrayList() }.add(value)
        }
        fun first(k: String) = tags[k]?.firstOrNull() ?: ""
        fun all(k: String) = tags[k]?.filter { it.isNotEmpty() } ?: emptyList()
        return Meta(
            name = first("name:en").ifEmpty { first("name") },
            namespace = first("namespace"),
            version = first("version"),
            description = first("description:en").ifEmpty { first("description") },
            matches = all("match"),
            includes = all("include"),
            excludes = all("exclude"),
            excludeMatches = all("exclude-match"),
            requires = all("require"),
            resources = all("resource").mapNotNull { v ->
                val parts = v.split(Regex("\\s+"), limit = 2)
                if (parts.size == 2 && parts[0].isNotEmpty() &&
                    (parts[1].startsWith("https://") || parts[1].startsWith("http://"))
                ) parts[0] to parts[1].trim() else null
            },
            grants = all("grant"),
            runAt = first("run-at").ifEmpty { "document-idle" },
            noframes = tags.containsKey("noframes"),
            raw = block
        )
    }

    // ---- Download / cache ----

    private fun fetch(url: String): String = String(fetchBytes(url, MAX_SIZE).first, Charsets.UTF_8)

    /** Body and Content-Type of [url] (at most [limit] bytes). */
    private fun fetchBytes(url: String, limit: Int): Pair<ByteArray, String> {
        var conn: HttpURLConnection? = null
        try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 15_000
                readTimeout = 30_000
                setRequestProperty("User-Agent", "NeonBrowser (userscripts)")
                setRequestProperty("Accept", "text/javascript, application/javascript, */*")
            }
            val code = conn.responseCode
            if (code !in 200..299) throw java.io.IOException("HTTP $code")
            val bytes = conn.inputStream.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(32 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    if (out.size() > limit) throw java.io.IOException("too large")
                }
                out.toByteArray()
            }
            return bytes to (conn.contentType ?: "")
        } finally {
            try { conn?.disconnect() } catch (e: Exception) { /* ignore */ }
        }
    }

    /** Some @require CDNs are unreachable from many networks: try mirrors. */
    private fun fetchRequire(url: String): String {
        val candidates = ArrayList<String>()
        candidates.add(url)
        if (url.contains("cdn.bootcdn.net/ajax/libs/")) {
            candidates.add(url.replace("cdn.bootcdn.net", "cdnjs.cloudflare.com"))
        }
        if (url.startsWith("http://")) candidates.add("https://" + url.removePrefix("http://"))
        var last: Exception? = null
        for (u in candidates) {
            try {
                return fetch(u)
            } catch (e: Exception) {
                last = e
            }
        }
        throw last ?: java.io.IOException("require failed")
    }

    /**
     * Downloads [url] (and its @require libs) for catalog entry [id] and
     * caches it. Blocking: call off the main thread. Returns a result map
     * for Dart: ok, version, name or error.
     */
    fun install(ctx: Context, id: String, url: String): Map<String, Any?> {
        return try {
            if (!url.startsWith("https://")) throw IllegalArgumentException("bad url")
            val code = fetch(url)
            val meta = parseMeta(code) ?: throw IllegalStateException("no metadata block")
            val req = StringBuilder()
            for (r in meta.requires) {
                req.append("\n/* @require ").append(r.replace("*/", "")).append(" */\n")
                req.append(fetchRequire(r)).append("\n;\n")
            }
            val res = fetchResources(meta.resources)
            codeFile(ctx, id).writeText(code)
            reqFile(ctx, id).writeText(req.toString())
            resFile(ctx, id).writeText(res)
            val now = System.currentTimeMillis()
            infoFile(ctx, id).writeText(
                JSONObject().put("url", url).put("updated", now).put("version", meta.version).toString()
            )
            cache.remove(id)
            load(ctx, id)
            mapOf("ok" to true, "version" to meta.version, "name" to meta.name)
        } catch (e: Exception) {
            mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName))
        }
    }

    /**
     * Downloads a script's `@resource` files for GM_getResourceText /
     * GM_getResourceURL. A resource that fails makes the install fail
     * (like a failed @require), so the script never runs half set up.
     */
    private fun fetchResources(list: List<Pair<String, String>>): String {
        val out = JSONObject()
        var total = 0
        for ((name, rawUrl) in list) {
            val url = rawUrl.substringBefore('#')
            val (bytes, type) = fetchBytes(
                if (url.startsWith("http://")) "https://" + url.removePrefix("http://") else url,
                MAX_RESOURCE
            )
            total += bytes.size
            if (total > MAX_RESOURCES_TOTAL) throw java.io.IOException("resources too large")
            out.put(name, JSONObject().put("m", resourceMime(url, type))
                .put("b", android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP)))
        }
        return out.toString()
    }

    /** raw.githubusercontent.com etc. serve everything as text/plain: trust the extension first. */
    private fun resourceMime(url: String, type: String): String {
        val ext = url.substringBefore('?').substringAfterLast('.', "").lowercase()
        return when (ext) {
            "css" -> "text/css"
            "js" -> "text/javascript"
            "json" -> "application/json"
            "html", "htm" -> "text/html"
            "png" -> "image/png"
            "jpg", "jpeg" -> "image/jpeg"
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "svg" -> "image/svg+xml"
            "woff2" -> "font/woff2"
            "woff" -> "font/woff"
            else -> type.substringBefore(';').trim().ifEmpty { "application/octet-stream" }
        }
    }

    fun remove(ctx: Context, id: String) {
        cache.remove(id)
        codeFile(ctx, id).delete()
        reqFile(ctx, id).delete()
        resFile(ctx, id).delete()
        infoFile(ctx, id).delete()
    }

    fun load(ctx: Context, id: String): Script? {
        cache[id]?.let { return it }
        return try {
            val f = codeFile(ctx, id)
            if (!f.exists()) return null
            val code = f.readText()
            val meta = parseMeta(code) ?: return null
            val req = reqFile(ctx, id).let { if (it.exists()) it.readText() else "" }
            val info = infoFile(ctx, id).let { if (it.exists()) JSONObject(it.readText()) else JSONObject() }
            val res = resFile(ctx, id).let { f2 ->
                if (!f2.exists()) "{}" else try {
                    JSONObject(f2.readText()).toString()
                } catch (e: Exception) {
                    Log.w(TAG, "$id: bad resource cache", e)
                    "{}"
                }
            }
            if (meta.resources.isNotEmpty() && res == "{}") {
                // Cached before 1.0.4 (no resources yet): refreshed on next start.
                Log.w(TAG, "$id: @resource files missing; re-downloaded on the next refresh")
            }
            val s = Script(id, meta, req + "\n" + code, info.optLong("updated", f.lastModified()), res)
            cache[id] = s
            s
        } catch (e: Exception) {
            null
        }
    }

    /** Enabled scripts that are downloaded and parse. */
    fun active(ctx: Context): List<Script> =
        BrowserConfig.userScripts.mapNotNull { load(ctx, it) }

    fun status(ctx: Context): Map<String, Any?> {
        val out = HashMap<String, Any?>()
        for (id in BrowserConfig.userScripts) {
            val s = load(ctx, id) ?: continue
            out[id] = mapOf("version" to s.meta.version, "updated" to s.updated)
        }
        return out
    }

    /** Re-downloads enabled scripts older than a week (keeps the old copy on failure). */
    fun refreshStale(ctx: Context): Boolean {
        var changed = false
        val now = System.currentTimeMillis()
        for (id in BrowserConfig.userScripts.toList()) {
            try {
                val infoF = infoFile(ctx, id)
                if (!infoF.exists()) continue
                val info = JSONObject(infoF.readText())
                val resMissing = !resFile(ctx, id).exists() &&
                    (load(ctx, id)?.meta?.resources?.isNotEmpty() == true)
                if (now - info.optLong("updated", 0L) < REFRESH_MS && !resMissing) continue
                val url = info.optString("url")
                if (url.isEmpty()) continue
                val r = install(ctx, id, url)
                if (r["ok"] == true) changed = true
            } catch (e: Exception) {
                // Try again next start.
            }
        }
        return changed
    }

    // ---- Injection ----

    private fun jsList(list: List<String>): String {
        val arr = JSONArray()
        list.forEach { arr.put(it) }
        return arr.toString()
    }

    /**
     * The injected source for [s] in one tab. [bridge] is the tab's random
     * JavascriptInterface name, [token] its secret, [hub] the random name
     * of the per-frame callback hub (GM_xmlhttpRequest answers, menu
     * commands).
     */
    fun wrap(s: Script, bridge: String, token: String, hub: String): String {
        val m = s.meta
        val info = JSONObject()
            .put("name", m.name).put("namespace", m.namespace).put("version", m.version)
            .put("description", m.description).put("runAt", m.runAt)
            .put("matches", JSONArray(m.matches)).put("includes", JSONArray(m.includes))
            .put("excludes", JSONArray(m.excludes)).put("grant", JSONArray(m.grants))
        val sb = StringBuilder(s.source.length + 12_000)
        sb.append("(function(){\n")
        sb.append("var __nId=").append(JSONObject.quote(s.id))
            .append(",__nT=").append(JSONObject.quote(token))
            .append(",__nBN=").append(JSONObject.quote(bridge))
            .append(",__nHN=").append(JSONObject.quote(hub))
            .append(",__nRunAt=").append(JSONObject.quote(m.runAt))
            .append(",__nNoFrames=").append(m.noframes)
            .append(",__nMT=").append(jsList(m.matches))
            .append(",__nIN=").append(jsList(m.includes))
            .append(",__nEX=").append(jsList(m.excludes))
            .append(",__nEXM=").append(jsList(m.excludeMatches))
            .append(",__nInfo=").append(info.toString())
            .append(",__nMeta=").append(JSONObject.quote(m.raw))
            .append(",__nRes=").append(s.resources)
            .append(";\n")
        sb.append(Scripts.US_PRELUDE)
        sb.append("\nvar __nRun=function(){(function(unsafeWindow,GM,GM_info,GM_addStyle,GM_addElement,GM_getValue,GM_setValue,GM_deleteValue,GM_listValues,GM_addValueChangeListener,GM_removeValueChangeListener,GM_xmlhttpRequest,GM_download,GM_openInTab,GM_setClipboard,GM_notification,GM_registerMenuCommand,GM_unregisterMenuCommand,GM_getResourceText,GM_getResourceURL,GM_log,GM_getTab,GM_saveTab,GM_getTabs,GM_cookie,GM_getValues,GM_setValues,GM_deleteValues){\n")
        sb.append(s.source)
        sb.append("\n}).call(window,window,__nG.GM,__nG.GM_info,__nG.GM_addStyle,__nG.GM_addElement,__nG.GM_getValue,__nG.GM_setValue,__nG.GM_deleteValue,__nG.GM_listValues,__nG.GM_addValueChangeListener,__nG.GM_removeValueChangeListener,__nG.GM_xmlhttpRequest,__nG.GM_download,__nG.GM_openInTab,__nG.GM_setClipboard,__nG.GM_notification,__nG.GM_registerMenuCommand,__nG.GM_unregisterMenuCommand,__nG.GM_getResourceText,__nG.GM_getResourceURL,__nG.GM_log,__nG.GM_getTab,__nG.GM_saveTab,__nG.GM_getTabs,__nG.GM_cookie,__nG.GM_getValues,__nG.GM_setValues,__nG.GM_deleteValues);};\n")
        sb.append(Scripts.US_LAUNCH)
        sb.append("\n})();\n//# sourceURL=neon-extension-").append(safeId(s.id)).append(".user.js\n")
        return sb.toString()
    }
}
