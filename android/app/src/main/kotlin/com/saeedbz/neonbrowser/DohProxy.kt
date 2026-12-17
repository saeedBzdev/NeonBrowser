package com.saeedbz.neonbrowser

import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.URI
import java.util.concurrent.Executors

/**
 * Tiny in-app HTTP proxy on 127.0.0.1 that gives the WebView DNS over
 * HTTPS without taking requests away from Chromium.
 *
 * The WebView is pointed at it with androidx.webkit ProxyController.
 * HTTPS / WebSocket traffic arrives as `CONNECT host:port`: the host is
 * resolved through [Doh.lookup] and the raw bytes are tunnelled, so TLS,
 * HTTP/2, the HTTP cache, cookies and redirects all stay in Chromium.
 * Plain http:// requests are forwarded with the request line rewritten
 * and `Connection: close`. Only loopback is listened on.
 */
object DohProxy {
    @Volatile var active = false
        private set
    @Volatile private var server: ServerSocket? = null
    private val pool = Executors.newCachedThreadPool { r ->
        Thread(r, "neon-doh-proxy").apply { isDaemon = true }
    }
    private val direct = java.util.concurrent.Executor { it.run() }

    val supported: Boolean by lazy {
        try {
            WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)
        } catch (e: Exception) {
            false
        }
    }

    /** Turns the override on/off to match BrowserConfig.doh. Main thread. */
    fun apply() {
        if (!supported) {
            active = false
            return
        }
        try {
            if (BrowserConfig.doh) {
                val port = ensureServer() ?: run { active = false; return }
                val config = ProxyConfig.Builder()
                    .addProxyRule("127.0.0.1:$port")
                    .build()
                ProxyController.getInstance().setProxyOverride(config, direct) {}
                active = true
            } else if (active) {
                ProxyController.getInstance().clearProxyOverride(direct) {}
                active = false
            }
        } catch (e: Exception) {
            active = false
        }
    }

    private fun ensureServer(): Int? {
        server?.let { if (!it.isClosed) return it.localPort }
        return try {
            val s = ServerSocket(0, 64, InetAddress.getByName("127.0.0.1"))
            server = s
            Thread({ acceptLoop(s) }, "neon-doh-accept").apply { isDaemon = true }.start()
            s.localPort
        } catch (e: Exception) {
            null
        }
    }

    private fun acceptLoop(s: ServerSocket) {
        while (!s.isClosed) {
            val client = try {
                s.accept()
            } catch (e: Exception) {
                break
            }
            pool.execute { handle(client) }
        }
    }

    private fun handle(client: Socket) {
        var upstream: Socket? = null
        try {
            client.tcpNoDelay = true
            client.soTimeout = 30_000
            val input = BufferedInputStream(client.getInputStream(), 16 * 1024)
            val head = readHead(input) ?: return client.close()
            val lines = head.split("\r\n")
            val parts = lines[0].split(' ')
            if (parts.size < 3) return client.close()
            val method = parts[0]
            val out = client.getOutputStream()
            if (method.equals("CONNECT", ignoreCase = true)) {
                val target = parts[1]
                val colon = target.lastIndexOf(':')
                val host = (if (colon > 0) target.substring(0, colon) else target).trim('[', ']')
                val port = if (colon > 0) target.substring(colon + 1).toIntOrNull() ?: 443 else 443
                upstream = connect(host, port)
                if (upstream == null) {
                    out.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n".toByteArray())
                    out.flush()
                    return client.close()
                }
                out.write("HTTP/1.1 200 Connection Established\r\n\r\n".toByteArray())
                out.flush()
            } else {
                val uri = URI(parts[1])
                val host = uri.host ?: return client.close()
                val port = if (uri.port > 0) uri.port else 80
                upstream = connect(host, port)
                if (upstream == null) {
                    out.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n".toByteArray())
                    out.flush()
                    return client.close()
                }
                val path = (uri.rawPath ?: "").ifEmpty { "/" } +
                    (uri.rawQuery?.let { "?$it" } ?: "")
                val sb = StringBuilder("$method $path ${parts[2]}\r\n")
                for (line in lines.drop(1)) {
                    if (line.isEmpty()) continue
                    val name = line.substringBefore(':').trim().lowercase()
                    if (name == "proxy-connection" || name == "proxy-authorization" ||
                        name == "connection" || name == "keep-alive"
                    ) continue
                    sb.append(line).append("\r\n")
                }
                sb.append("Connection: close\r\n\r\n")
                upstream.getOutputStream().write(sb.toString().toByteArray(Charsets.ISO_8859_1))
                upstream.getOutputStream().flush()
            }
            client.soTimeout = 0
            val up = upstream
            val reverse = pool.submit(Runnable { pipe(up.getInputStream(), out, client) })
            pipe(input, up.getOutputStream(), up)
            reverse.get()
        } catch (e: Exception) {
            // Connection reset / timeout: just close both ends.
        } finally {
            try { upstream?.close() } catch (_: Exception) {}
            try { client.close() } catch (_: Exception) {}
        }
    }

    /** Request line + headers up to the blank line (max 64 KB). */
    private fun readHead(input: InputStream): String? {
        val buf = ByteArrayOutputStream(1024)
        var state = 0
        while (buf.size() < 65536) {
            val b = input.read()
            if (b < 0) return null
            buf.write(b)
            state = when {
                b == '\r'.code && (state == 0 || state == 2) -> state + 1
                b == '\n'.code && (state == 1 || state == 3) -> state + 1
                else -> 0
            }
            if (state == 4) return buf.toString(Charsets.ISO_8859_1.name()).trimEnd()
        }
        return null
    }

    private fun connect(host: String, port: Int): Socket? {
        val addrs: List<InetAddress> = try {
            if (isIpLiteral(host)) listOf(InetAddress.getByName(host)) else Doh.lookup(host)
        } catch (e: Exception) {
            return null
        }
        for (a in addrs.take(4)) {
            val s = Socket()
            try {
                s.tcpNoDelay = true
                s.connect(InetSocketAddress(a, port), 6_000)
                return s
            } catch (e: Exception) {
                try { s.close() } catch (_: Exception) {}
            }
        }
        return null
    }

    private fun isIpLiteral(h: String): Boolean =
        h.contains(':') || h.all { it.isDigit() || it == '.' }

    private fun pipe(from: InputStream, to: OutputStream, toSocket: Socket) {
        val buf = ByteArray(32 * 1024)
        try {
            while (true) {
                val n = from.read(buf)
                if (n < 0) break
                to.write(buf, 0, n)
                to.flush()
            }
        } catch (e: Exception) {
            // fall through
        } finally {
            try { toSocket.shutdownOutput() } catch (_: Exception) {}
        }
    }
}
