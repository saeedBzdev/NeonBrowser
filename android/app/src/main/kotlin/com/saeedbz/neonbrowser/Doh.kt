package com.saeedbz.neonbrowser

import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import okhttp3.Dns
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.dnsoverhttps.DnsOverHttps
import java.net.InetAddress
import java.util.concurrent.TimeUnit

/**
 * DNS over HTTPS (chosen provider, Quad9 by default) for requests the WebView lets us intercept.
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
    class Provider(val id: String, val url: String, val bootstrap: List<String>)

    /** Presets (mirrored by name in lib/main.dart DohProvider). */
    val PROVIDERS = listOf(
        Provider("quad9", "https://dns.quad9.net/dns-query", listOf("9.9.9.9", "149.112.112.112")),
        Provider("cloudflare", "https://cloudflare-dns.com/dns-query", listOf("1.1.1.1", "1.0.0.1")),
        Provider("google", "https://dns.google/dns-query", listOf("8.8.8.8", "8.8.4.4")),
        Provider("adguard", "https://dns.adguard-dns.com/dns-query", listOf("94.140.14.14", "94.140.15.15")),
        Provider("nextdns", "https://dns.nextdns.io/dns-query", emptyList()),
        Provider("mullvad", "https://dns.mullvad.net/dns-query", listOf("194.242.2.2")),
        Provider("shecan", "https://free.shecan.ir/dns-query", listOf("178.22.122.100", "185.51.200.2")),
        Provider("electro", "https://dns.electrotm.org/dns-query", emptyList()),
        Provider("403", "https://dns.403.online/dns-query", emptyList()),
        Provider("begzar", "https://dns.begzar.ir/dns-query", emptyList()),
    )

    fun current(): Provider {
        if (BrowserConfig.dohProvider == "custom") {
            val u = BrowserConfig.dohCustom.trim()
            if (u.startsWith("https://")) return Provider("custom", u, emptyList())
        }
        return PROVIDERS.firstOrNull { it.id == BrowserConfig.dohProvider } ?: PROVIDERS[0]
    }

    private val skippedRequestHeaders = setOf("accept-encoding", "cookie", "range")
    private val droppedResponseHeaders =
        setOf("content-encoding", "content-length", "transfer-encoding", "set-cookie")

    private val bootstrapClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()
    }

    @Volatile private var cachedUrl = ""
    @Volatile private var cachedClient: OkHttpClient? = null

    /** Plain client whose DNS resolves the DoH host itself from its bootstrap IPs. */
    private fun resolverClient(p: Provider): OkHttpClient {
        if (p.bootstrap.isEmpty()) return bootstrapClient
        val host = p.url.toHttpUrl().host
        val ips = p.bootstrap.map { InetAddress.getByName(it) }
        return bootstrapClient.newBuilder()
            .dns(object : Dns {
                override fun lookup(hostname: String): List<InetAddress> =
                    if (hostname.equals(host, true)) ips else Dns.SYSTEM.lookup(hostname)
            })
            .build()
    }

    private val client: OkHttpClient
        get() {
            val p = current()
            cachedClient?.let { if (cachedUrl == p.url) return it }
            val dns = DnsOverHttps.Builder()
                .client(bootstrapClient)
                .url(p.url.toHttpUrl())
                .apply {
                    if (p.bootstrap.isNotEmpty()) {
                        bootstrapDnsHosts(p.bootstrap.map { InetAddress.getByName(it) })
                    }
                }
                .build()
            val c = bootstrapClient.newBuilder()
                .dns(dns)
                .followRedirects(false)
                .followSslRedirects(false)
                .connectTimeout(15, TimeUnit.SECONDS)
                .readTimeout(30, TimeUnit.SECONDS)
                .build()
            cachedClient = c
            cachedUrl = p.url
            return c
        }

    /**
     * Raw DNS message over DoH (RFC 8484 POST) for the App Tracking
     * Protection forwarder. null on any failure (caller falls back).
     */
    fun query(message: ByteArray): ByteArray? {
        return try {
            val p = current()
            val req = Request.Builder()
                .url(p.url)
                .header("Accept", "application/dns-message")
                .post(message.toRequestBody("application/dns-message".toMediaType()))
                .build()
            resolverClient(p).newCall(req).execute().use { r ->
                if (!r.isSuccessful) null else r.body?.bytes()
            }
        } catch (e: Exception) {
            null
        }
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
