package com.saeedbz.neonbrowser

import android.content.Context
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import okhttp3.Cache
import okhttp3.ConnectionPool
import okhttp3.Dns
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.dnsoverhttps.DnsOverHttps
import java.io.File
import java.net.Inet4Address
import java.net.InetAddress
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * DNS over HTTPS (chosen provider, Quad9 by default).
 *
 * Main path (WebView with PROXY_OVERRIDE, i.e. almost every device): the
 * WebView is routed through [DohProxy], a tiny in-app proxy on 127.0.0.1
 * that only resolves host names here and tunnels the bytes (CONNECT), so
 * TLS, HTTP/2, the HTTP cache and cookies stay inside Chromium and every
 * request (POST, redirects, media, WebSockets, service workers) gets DoH.
 *
 * Fallback (old WebView without proxy override): main-frame GETs only are
 * fetched with one shared OkHttp client (disk cache, HTTP/2, connection
 * pool, cached DoH answers); everything else loads normally.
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

    @Volatile private var cacheDir: File? = null

    fun init(context: Context) {
        if (cacheDir == null) cacheDir = File(context.applicationContext.cacheDir, "doh_http")
    }

    private val bootstrapClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectionPool(ConnectionPool(8, 5, TimeUnit.MINUTES))
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(10, TimeUnit.SECONDS)
            .build()
    }

    // ---- Resolver with a small answer cache ----

    private class Answer(val ips: List<InetAddress>, val expires: Long)

    private val answers = ConcurrentHashMap<String, Answer>()
    private const val TTL_MS = 5 * 60_000L
    @Volatile private var dnsUrl = ""
    @Volatile private var dnsClient: DnsOverHttps? = null

    private fun dohDns(): DnsOverHttps {
        val p = current()
        dnsClient?.let { if (dnsUrl == p.url) return it }
        val d = DnsOverHttps.Builder()
            .client(bootstrapClient)
            .url(p.url.toHttpUrl())
            .apply {
                if (p.bootstrap.isNotEmpty()) {
                    bootstrapDnsHosts(p.bootstrap.map { InetAddress.getByName(it) })
                }
            }
            .build()
        answers.clear()
        dnsClient = d
        dnsUrl = p.url
        return d
    }

    /** Called when the provider changes. */
    fun clearCache() = answers.clear()

    /**
     * DoH lookup (IPv4 first), cached for a few minutes. Falls back to the
     * system resolver when the DoH server cannot be reached, like the old
     * interceptor did, so a blocked resolver never breaks browsing.
     */
    fun lookup(host: String): List<InetAddress> {
        val h = host.trim().trimEnd('.').lowercase()
        val now = System.currentTimeMillis()
        answers[h]?.let { if (it.expires > now && it.ips.isNotEmpty()) return it.ips }
        val ips = try {
            dohDns().lookup(h)
        } catch (e: Exception) {
            emptyList()
        }.ifEmpty {
            return Dns.SYSTEM.lookup(h)
        }.sortedBy { if (it is Inet4Address) 0 else 1 }
        if (answers.size > 512) answers.clear()
        answers[h] = Answer(ips, now + TTL_MS)
        return ips
    }

    private val cachedDns = object : Dns {
        override fun lookup(hostname: String): List<InetAddress> = Doh.lookup(hostname)
    }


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

    /** One shared client for the fallback interceptor. */
    private val client: OkHttpClient by lazy {
        bootstrapClient.newBuilder()
            .dns(cachedDns)
            .apply { cacheDir?.let { cache(Cache(it, 32L * 1024 * 1024)) } }
            .followRedirects(false)
            .followSslRedirects(false)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .build()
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

    /**
     * Fallback for WebViews without proxy override: main-frame GETs only
     * (sub-resources keep Chromium's own cache / HTTP2 / QUIC).
     * null = let the WebView load it itself.
     */
    fun fetch(request: WebResourceRequest, cookies: CookieManager?): WebResourceResponse? {
        if (!request.isForMainFrame) return null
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
