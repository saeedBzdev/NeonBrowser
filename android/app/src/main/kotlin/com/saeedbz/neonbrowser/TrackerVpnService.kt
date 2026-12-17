package com.saeedbz.neonbrowser

import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.ParcelFileDescriptor
import java.io.ByteArrayOutputStream
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * App Tracking Protection (beta): a local, DNS-only VPN.
 *
 * The tunnel routes nothing but one fake DNS server address (10.111.222.2),
 * so only DNS queries of other apps enter it; all their other traffic goes
 * straight to the network. Each query is parsed: tracker domains (same
 * EasyList/EasyPrivacy list as the browser) are answered locally with
 * 0.0.0.0 / :: (NXDOMAIN for other record types); the rest is forwarded
 * over DNS-over-HTTPS to the provider chosen in Settings (Quad9 by
 * default), falling back to plain UDP to 9.9.9.9 from a protected socket
 * when DoH fails. Nothing leaves the
 * phone except the forwarded queries.
 *
 * Limits: apps with their own DoH/DoT or hard-coded DNS, and Android
 * "Private DNS" in strict mode, bypass it. IPv4 DNS only.
 */
class TrackerVpnService : VpnService() {

    companion object {
        const val ACTION_START = "com.saeedbz.neonbrowser.VPN_START"
        const val ACTION_STOP = "com.saeedbz.neonbrowser.VPN_STOP"
        private const val VPN_ADDRESS = "10.111.222.1"
        private const val DNS_ADDRESS = "10.111.222.2"
        private const val UPSTREAM = "9.9.9.9"

        @Volatile var running = false
            private set
        val blocked = AtomicInteger(0)
        val forwarded = AtomicInteger(0)

        fun start(ctx: Context) {
            ctx.startService(Intent(ctx, TrackerVpnService::class.java).setAction(ACTION_START))
        }

        fun stop(ctx: Context) {
            ctx.startService(Intent(ctx, TrackerVpnService::class.java).setAction(ACTION_STOP))
        }
    }

    private var tun: ParcelFileDescriptor? = null
    private var worker: Thread? = null
    private var pool: ExecutorService? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopVpn()
            stopSelf()
            return START_NOT_STICKY
        }
        startVpn()
        return START_STICKY
    }

    override fun onRevoke() {
        stopVpn()
        stopSelf()
        super.onRevoke()
    }

    override fun onDestroy() {
        stopVpn()
        super.onDestroy()
    }

    @Synchronized
    private fun startVpn() {
        if (tun != null) return
        val builder = Builder()
            .setSession("NeonBrowser · App Tracking Protection")
            .addAddress(VPN_ADDRESS, 32)
            .addDnsServer(DNS_ADDRESS)
            .addRoute(DNS_ADDRESS, 32)
            .setBlocking(true)
        try {
            // The browser already blocks trackers itself.
            builder.addDisallowedApplication(packageName)
        } catch (e: Exception) {
            // Not fatal.
        }
        val fd = try {
            builder.establish()
        } catch (e: Exception) {
            null
        }
        if (fd == null) {
            stopSelf()
            return
        }
        tun = fd
        running = true
        pool = Executors.newFixedThreadPool(4)
        worker = Thread({ loop(fd) }, "neon-vpn").also { it.start() }
    }

    @Synchronized
    private fun stopVpn() {
        running = false
        try {
            tun?.close()
        } catch (e: Exception) {
            // ignore
        }
        tun = null
        pool?.shutdownNow()
        pool = null
        worker?.interrupt()
        worker = null
    }

    private fun loop(fd: ParcelFileDescriptor) {
        TrackerBlocker.load(this)
        val input = FileInputStream(fd.fileDescriptor)
        val output = FileOutputStream(fd.fileDescriptor)
        val buffer = ByteArray(32767)
        try {
            while (running) {
                val n = input.read(buffer)
                if (n <= 0) continue
                try {
                    handlePacket(buffer.copyOf(n), output)
                } catch (e: Exception) {
                    // Drop malformed packets.
                }
            }
        } catch (e: Exception) {
            // Tunnel closed.
        }
    }

    private fun handlePacket(pkt: ByteArray, output: FileOutputStream) {
        if (pkt.size < 28) return
        if ((pkt[0].toInt() shr 4) and 0xF != 4) return
        val ihl = (pkt[0].toInt() and 0x0F) * 4
        if (pkt[9].toInt() and 0xFF != 17) return // UDP only
        if (pkt.size < ihl + 8) return
        val srcPort = u16(pkt, ihl)
        val dstPort = u16(pkt, ihl + 2)
        if (dstPort != 53) return
        val udpLen = u16(pkt, ihl + 4)
        val dnsOff = ihl + 8
        val dnsLen = minOf(udpLen - 8, pkt.size - dnsOff)
        if (dnsLen < 12) return
        val query = pkt.copyOfRange(dnsOff, dnsOff + dnsLen)
        val srcIp = pkt.copyOfRange(12, 16)
        val dstIp = pkt.copyOfRange(16, 20)
        val question = DnsPackets.parseQuestion(query)
        if (question != null && TrackerBlocker.isBlocked(question.name)) {
            blocked.incrementAndGet()
            write(output, DnsPackets.ipUdp(dstIp, srcIp, 53, srcPort, DnsPackets.blockedAnswer(query, question)))
            return
        }
        val executor = pool ?: return
        executor.execute {
            // Encrypted first: the chosen DoH provider (this app is outside
            // the tunnel, so its HTTPS goes straight out).
            val viaDoh = Doh.query(query)
            if (viaDoh != null && viaDoh.size >= 12) {
                forwarded.incrementAndGet()
                write(output, DnsPackets.ipUdp(dstIp, srcIp, 53, srcPort, viaDoh))
                return@execute
            }
            try {
                DatagramSocket().use { sock ->
                    protect(sock)
                    sock.soTimeout = 5000
                    sock.send(DatagramPacket(query, query.size, InetAddress.getByName(UPSTREAM), 53))
                    val resp = ByteArray(4096)
                    val packet = DatagramPacket(resp, resp.size)
                    sock.receive(packet)
                    forwarded.incrementAndGet()
                    write(output, DnsPackets.ipUdp(dstIp, srcIp, 53, srcPort, resp.copyOf(packet.length)))
                }
            } catch (e: Exception) {
                // Timeout / offline: the app retries.
            }
        }
    }

    private fun write(output: FileOutputStream, packet: ByteArray) {
        if (!running) return
        synchronized(output) {
            try {
                output.write(packet)
            } catch (e: Exception) {
                // Tunnel closed.
            }
        }
    }

    private fun u16(b: ByteArray, off: Int): Int =
        ((b[off].toInt() and 0xFF) shl 8) or (b[off + 1].toInt() and 0xFF)
}

/** Minimal DNS / IPv4 / UDP packet helpers for the VPN. */
object DnsPackets {
    class Question(val name: String, val type: Int, val end: Int)

    fun parseQuestion(msg: ByteArray): Question? {
        if (msg.size < 12) return null
        val qd = ((msg[4].toInt() and 0xFF) shl 8) or (msg[5].toInt() and 0xFF)
        if (qd < 1) return null
        var i = 12
        val sb = StringBuilder()
        while (i < msg.size) {
            val len = msg[i].toInt() and 0xFF
            if (len == 0) {
                i++
                break
            }
            if (len and 0xC0 != 0) return null // no compression in questions
            if (i + 1 + len > msg.size) return null
            if (sb.isNotEmpty()) sb.append('.')
            for (k in 0 until len) sb.append((msg[i + 1 + k].toInt() and 0xFF).toChar())
            i += 1 + len
        }
        if (i + 4 > msg.size) return null
        val type = ((msg[i].toInt() and 0xFF) shl 8) or (msg[i + 1].toInt() and 0xFF)
        return Question(sb.toString().lowercase(), type, i + 4)
    }

    /** A for 0.0.0.0, AAAA for ::, NXDOMAIN otherwise. */
    fun blockedAnswer(query: ByteArray, q: Question): ByteArray {
        val answer = q.type == 1 || q.type == 28
        val out = ByteArrayOutputStream()
        out.write(query[0].toInt())
        out.write(query[1].toInt())
        out.write(0x80 or (query[2].toInt() and 0x79)) // QR, opcode, RD
        out.write(0x80 or (if (answer) 0 else 3)) // RA, rcode
        out.write(0); out.write(1) // QDCOUNT
        out.write(0); out.write(if (answer) 1 else 0) // ANCOUNT
        out.write(0); out.write(0) // NSCOUNT
        out.write(0); out.write(0) // ARCOUNT
        out.write(query, 12, q.end - 12)
        if (answer) {
            out.write(0xC0); out.write(0x0C) // name -> question
            out.write(0); out.write(q.type)
            out.write(0); out.write(1) // IN
            out.write(0); out.write(0); out.write(0); out.write(60) // TTL
            val len = if (q.type == 1) 4 else 16
            out.write(0); out.write(len)
            out.write(ByteArray(len))
        }
        return out.toByteArray()
    }

    fun ipUdp(src: ByteArray, dst: ByteArray, srcPort: Int, dstPort: Int, payload: ByteArray): ByteArray {
        val total = 28 + payload.size
        val b = ByteArray(total)
        b[0] = 0x45
        put16(b, 2, total)
        b[6] = 0x40 // don't fragment
        b[8] = 64 // TTL
        b[9] = 17 // UDP
        System.arraycopy(src, 0, b, 12, 4)
        System.arraycopy(dst, 0, b, 16, 4)
        put16(b, 10, checksum(b, 0, 20))
        put16(b, 20, srcPort)
        put16(b, 22, dstPort)
        put16(b, 24, 8 + payload.size)
        // UDP checksum 0 = not computed (allowed for IPv4).
        System.arraycopy(payload, 0, b, 28, payload.size)
        return b
    }

    private fun put16(b: ByteArray, off: Int, v: Int) {
        b[off] = (v shr 8 and 0xFF).toByte()
        b[off + 1] = (v and 0xFF).toByte()
    }

    private fun checksum(b: ByteArray, off: Int, len: Int): Int {
        var sum = 0
        var i = off
        while (i < off + len) {
            sum += ((b[i].toInt() and 0xFF) shl 8) or (b[i + 1].toInt() and 0xFF)
            i += 2
        }
        while (sum shr 16 != 0) sum = (sum and 0xFFFF) + (sum shr 16)
        return sum.inv() and 0xFFFF
    }
}
