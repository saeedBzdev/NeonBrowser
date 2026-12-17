package com.saeedbz.neonbrowser

import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.dnsoverhttps.DnsOverHttps
import java.net.InetAddress
import java.util.concurrent.TimeUnit

/**
 * DNS over HTTPS (Quad9) for requests the WebView lets us intercept.
 *
 * Android WebView has no API to change its resolver, so when DoH is on,
 * every intercepted GET request (pages and sub-resources) is fetched here
 * with OkHttp, whose DNS goes to https://dns.quad9.net/dns-query. Cookies
 * are bridged both ways with the tab's CookieManager. Requests WebView
 * does not hand to shouldInterceptRequest (POST bodies, redirects, range
 * requests for media, WebSockets, service workers) still use the system
 * resolver — that is why the feature is "partial".
 */
object Doh {
    const val ENDPOINT = "https://dns.quad9.net/dns-query"

    private val skippedRequestHeaders = setOf("accept-encoding", "cookie", "range")
    private val droppedResponseHeaders =
        setOf("content-encoding", "content-length", "transfer-encoding", "set-cookie")

    private val client: OkHttpClient by lazy {
        val bootstrap = OkHttpClient.Builder().build()
        val dns = DnsOverHttps.Builder()
            .client(bootstrap)
            .url(ENDPOINT.toHttpUrl())
            .bootstrapDnsHosts(
                InetAddress.getByName("9.9.9.9"),
                InetAddress.getByName("149.112.112.112")
            )
            .build()
        bootstrap.newBuilder()
            .dns(dns)
            .followRedirects(false)
            .followSslRedirects(false)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .build()
    }

    /** null = let the WebView load it itself. */
    fun fetch(request: WebResourceRequest, cookies: CookieManager?): WebResourceResponse? {
        if (!request.method.equals("GET", ignoreCase = true)) return null
        val url = request.url.toString()
        if (!url.startsWith("https://") && !url.startsWith("http://")) return null
        val headers = request.requestHeaders ?: emptyMap()
        // Media range requests stream better through WebView's own stack.
        if (headers.keys.any { it.equals("Range", ignoreCase = true) }) return null
        return try {
            val builder = Request.Builder().url(url)
            for ((k, v) in headers) {
                if (k.lowercase() in skippedRequestHeaders) continue
                builder.header(k, v)
            }
            val cookie = cookies?.getCookie(url)
            if (!cookie.isNullOrEmpty()) builder.header("Cookie", cookie)
            val response = client.newCall(builder.build()).execute()
            if (cookies != null) {
                for (setCookie in response.headers("Set-Cookie")) {
                    cookies.setCookie(url, setCookie)
                }
            }
            val code = response.code
            // WebResourceResponse cannot carry redirects (3xx) or 1xx.
            if (code < 200 || code in 300..399 || code > 599) {
                response.close()
                return null
            }
            val body = response.body
            if (body == null) {
                response.close()
                return null
            }
            val contentType = response.header("Content-Type") ?: "application/octet-stream"
            val mime = contentType.substringBefore(';').trim()
                .ifEmpty { "application/octet-stream" }
            val charset = Regex("charset=([^;]+)", RegexOption.IGNORE_CASE)
                .find(contentType)?.groupValues?.getOrNull(1)?.trim('"', ' ')
            val out = HashMap<String, String>()
            for (name in response.headers.names()) {
                if (name.lowercase() in droppedResponseHeaders) continue
                out[name] = response.headers(name).joinToString(", ")
            }
            WebResourceResponse(
                mime,
                charset,
                code,
                response.message.ifBlank { "OK" },
                out,
                body.byteStream()
            )
        } catch (e: Exception) {
            null
        }
    }
}
