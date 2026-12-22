package com.saeedbz.neonbrowser

import android.util.Log
import org.json.JSONArray
import org.json.JSONTokener
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Online page translation (1.0.4). Talks to Google Translate's free web
 * endpoint from the app (never from page JavaScript: no CORS, and the page
 * gets no handle that can make requests). Only text the user asked to
 * translate (or a small sample, to detect a page that declares no
 * language) is sent, and only while translating / offering to translate.
 *
 * Endpoint: POST translate.googleapis.com/translate_a/t?client=gtx&sl=auto&tl=XX
 * with one `q` per segment; answer: one entry per q, `["text","src"]`
 * (or a bare string when the source language is fixed).
 */
object Translator {
    private const val TAG = "NeonTranslate"
    private const val ENDPOINT = "https://translate.googleapis.com/translate_a/t"
    /** Per request: Google rejects very large bodies. */
    const val MAX_REQUEST_CHARS = 4_500
    const val MAX_REQUEST_SEGMENTS = 120
    private const val MAX_RESPONSE = 4 * 1024 * 1024

    /** Two workers: a page's batches go out one at a time per tab. */
    val io: ExecutorService = Executors.newFixedThreadPool(2)

    class Result(val texts: List<String>, val source: String)

    /** Google's code for a target we keep as a base code ("zh" -> "zh-CN"). */
    fun googleTarget(code: String): String = when (normalize(code)) {
        "zh" -> "zh-CN"
        "he" -> "iw"
        "jv" -> "jw"
        "" -> "en"
        else -> normalize(code)
    }

    /**
     * Base language code from an html lang attribute or Google's answer:
     * "en-US" -> "en", "iw" -> "he", "zh-TW" -> "zh", "" for junk.
     */
    fun normalize(raw: String?): String {
        val base = raw?.trim()?.lowercase()?.replace('_', '-')?.substringBefore('-') ?: return ""
        if (!base.matches(Regex("^[a-z]{2,3}$"))) return ""
        return when (base) {
            "iw" -> "he"
            "jw" -> "jv"
            "in" -> "id"
            "pes", "prs" -> "fa"
            "und", "mul", "zxx" -> ""
            else -> base
        }
    }

    /**
     * Translates [texts] (each a plain-text segment) to [target]. Blocking:
     * call on [io]. Throws on network / format errors; the caller turns
     * that into a visible "translation failed" state.
     */
    fun translate(texts: List<String>, target: String): Result {
        if (texts.isEmpty()) return Result(emptyList(), "")
        val body = StringBuilder()
        for (t in texts) {
            if (body.isNotEmpty()) body.append('&')
            body.append("q=").append(URLEncoder.encode(t, "UTF-8"))
        }
        val url = ENDPOINT + "?client=gtx&sl=auto&tl=" +
            URLEncoder.encode(googleTarget(target), "UTF-8")
        val raw = post(url, body.toString())
        val parsed = JSONTokener(raw).nextValue()
        val arr: JSONArray = when (parsed) {
            is JSONArray -> parsed
            is String -> JSONArray().put(parsed)
            else -> throw java.io.IOException("unexpected answer")
        }
        // A single q may come back unwrapped: ["text","src"].
        val items: JSONArray = if (texts.size == 1 && arr.length() == 2 &&
            arr.opt(0) is String && arr.opt(1) is String
        ) JSONArray().put(arr) else arr
        if (items.length() != texts.size) {
            throw java.io.IOException("answer has ${items.length()} of ${texts.size} segments")
        }
        val out = ArrayList<String>(texts.size)
        val sources = HashMap<String, Int>()
        for (i in 0 until items.length()) {
            when (val e = items.opt(i)) {
                is JSONArray -> {
                    out.add(e.optString(0, texts[i]))
                    val src = normalize(e.optString(1, ""))
                    if (src.isNotEmpty()) sources[src] = (sources[src] ?: 0) + 1
                }
                is String -> out.add(e)
                else -> out.add(texts[i])
            }
        }
        val source = sources.maxByOrNull { it.value }?.key ?: ""
        return Result(out, source)
    }

    /** Language of a short text sample ("" when unknown). Blocking. */
    fun detect(sample: String): String {
        val s = sample.trim().take(400)
        if (s.isEmpty()) return ""
        return try {
            translate(listOf(s), "en").source
        } catch (e: Exception) {
            Log.w(TAG, "detect failed: ${e.javaClass.simpleName}")
            ""
        }
    }

    private fun post(url: String, form: String): String {
        var conn: HttpURLConnection? = null
        try {
            val bytes = form.toByteArray(Charsets.UTF_8)
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 15_000
                readTimeout = 30_000
                instanceFollowRedirects = true
                doOutput = true
                useCaches = false
                // No cookies, no referrer: Google sees only the text.
                setRequestProperty("Content-Type", "application/x-www-form-urlencoded;charset=UTF-8")
                setRequestProperty("Accept", "application/json, text/plain, */*")
                setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36")
                setFixedLengthStreamingMode(bytes.size)
            }
            conn.outputStream.use { it.write(bytes) }
            val code = conn.responseCode
            if (code !in 200..299) throw java.io.IOException("HTTP $code")
            val data = conn.inputStream.use { input ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    if (out.size() > MAX_RESPONSE) throw java.io.IOException("answer too large")
                }
                out.toByteArray()
            }
            return String(data, Charsets.UTF_8)
        } finally {
            try {
                conn?.disconnect()
            } catch (e: Exception) {
                Log.w(TAG, "disconnect failed", e)
            }
        }
    }
}
