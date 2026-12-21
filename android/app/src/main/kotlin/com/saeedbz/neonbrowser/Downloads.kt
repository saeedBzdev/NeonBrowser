package com.saeedbz.neonbrowser

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.IBinder
import android.os.SystemClock
import android.provider.MediaStore
import android.webkit.CookieManager
import android.webkit.MimeTypeMap
import android.webkit.URLUtil
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.FileProvider
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

/**
 * NeonBrowser's own downloader (Android's DownloadManager cannot pause).
 *
 * Each download streams into a private `.part` file with HttpURLConnection;
 * pause stops the stream, resume sends `Range: bytes=<done>-` and appends
 * (a server that ignores ranges restarts from zero). A foreground service
 * ([DownloadService]) keeps transfers alive with a progress notification.
 * Finished files are published to the public Downloads folder through
 * MediaStore on Android 10+, or to the app's external Downloads folder on
 * Android 7-9. State survives restarts (`downloads.json`); downloads that
 * were running when the process died come back paused.
 */
object Downloads {
    class Item(
        val id: Long,
        val url: String,
        var name: String,
        var mime: String?,
        val userAgent: String?,
        val incognito: Boolean
    ) {
        @Volatile var status = "pending" // pending|running|paused|failed|done
        @Volatile var done = 0L
        @Volatile var total = -1L
        @Volatile var speed = 0L
        @Volatile var resumable = true
        @Volatile var stop = 0 // 1 pause, 2 cancel
        var time = System.currentTimeMillis()
        var dest: String? = null
        /** Session cookie captured at start; never written to disk. */
        @Volatile var cookie: String? = null

        fun toJson(): JSONObject = JSONObject()
            .put("id", id).put("url", url).put("name", name).put("mime", mime ?: "")
            .put("ua", userAgent ?: "").put("incognito", incognito)
            .put("status", status).put("done", done).put("total", total)
            .put("resumable", resumable).put("time", time).put("dest", dest ?: "")

        fun toMap(): Map<String, Any?> = mapOf(
            "id" to id, "title" to name, "status" to status, "done" to done,
            "total" to total, "speed" to speed, "mime" to mime, "time" to time,
            "url" to url, "resumable" to resumable
        )

        companion object {
            fun fromJson(o: JSONObject): Item {
                val it = Item(
                    o.getLong("id"), o.getString("url"), o.optString("name"),
                    o.optString("mime").ifEmpty { null }, o.optString("ua").ifEmpty { null },
                    o.optBoolean("incognito")
                )
                it.status = o.optString("status", "paused")
                if (it.status == "running" || it.status == "pending") it.status = "paused"
                it.done = o.optLong("done")
                it.total = o.optLong("total", -1L)
                it.resumable = o.optBoolean("resumable", true)
                it.time = o.optLong("time")
                it.dest = o.optString("dest").ifEmpty { null }
                return it
            }
        }
    }

    private val items = LinkedHashMap<Long, Item>()
    private var loaded = false
    @Volatile private var lastSave = 0L
    private val saveLock = Any()
    private val lastId = java.util.concurrent.atomic.AtomicLong(0L)

    /**
     * Unique, time-ordered id. Two downloads started in the same
     * millisecond used to get the same id (same map slot, same .part file).
     */
    private fun newId(): Long {
        while (true) {
            val prev = lastId.get()
            val next = maxOf(System.currentTimeMillis(), prev + 1)
            if (lastId.compareAndSet(prev, next)) return next
        }
    }

    private fun ensure(ctx: Context) {
        synchronized(items) {
            if (loaded) return
            loaded = true
            try {
                val f = File(ctx.filesDir, "downloads.json")
                if (f.exists()) {
                    val arr = JSONArray(f.readText())
                    for (i in 0 until arr.length()) {
                        val item = Item.fromJson(arr.getJSONObject(i))
                        // Private-tab downloads in progress don't outlive the process.
                        if (item.incognito && item.status != "done") {
                            partFile(ctx, item).delete()
                            continue
                        }
                        items[item.id] = item
                        if (item.id > lastId.get()) lastId.set(item.id)
                    }
                }
            } catch (e: Exception) {
                android.util.Log.w("NeonDownloads", "downloads.json unreadable, starting empty", e)
            }
        }
    }

    /** Several download threads save at once: one writer at a time. */
    private fun save(ctx: Context) {
        synchronized(saveLock) {
            val arr = JSONArray()
            synchronized(items) { items.values.forEach { arr.put(it.toJson()) } }
            try {
                val f = File(ctx.filesDir, "downloads.json")
                val tmp = File(ctx.filesDir, "downloads.json.tmp")
                tmp.writeText(arr.toString())
                if (!tmp.renameTo(f)) android.util.Log.w("NeonDownloads", "rename downloads.json failed")
            } catch (e: Exception) {
                android.util.Log.w("NeonDownloads", "save failed", e)
            }
            lastSave = SystemClock.uptimeMillis()
        }
    }

    private fun partFile(ctx: Context, item: Item): File {
        val dir = File(ctx.filesDir, "partial")
        if (!dir.exists()) dir.mkdirs()
        return File(dir, "${item.id}.part")
    }

    fun active(): List<Item> = synchronized(items) {
        items.values.filter { it.status == "running" || it.status == "pending" }
    }

    /** Returns the file name, or null when the URL can't be downloaded. */
    fun start(
        ctx: Context,
        url: String,
        userAgent: String?,
        contentDisposition: String?,
        mimeType: String?,
        cookies: CookieManager?,
        incognito: Boolean = false,
        fileName: String? = null
    ): String? {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return null
        ensure(ctx)
        return try {
            val name = fileName?.let { cleanName(it) }?.takeIf { it.isNotEmpty() }
                ?: URLUtil.guessFileName(url, contentDisposition, mimeType)
            val item = Item(newId(), url, name,
                mimeType?.takeIf { it.isNotBlank() && it != "application/octet-stream" }
                    ?: guessMime(name), userAgent, incognito)
            item.cookie = cookies?.getCookie(url)
            synchronized(items) { items[item.id] = item }
            save(ctx)
            launch(ctx, item)
            name
        } catch (e: Exception) {
            null
        }
    }

    /** A file name from a page/userscript, without path parts or odd characters. */
    private fun cleanName(raw: String): String =
        raw.substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("[\\x00-\\x1f<>:\"|?*]"), "_").trim().take(150)

    /**
     * Saves bytes the page already has (blob:/data: downloads, GM_download
     * of blobs) straight into Downloads. Returns the file name or null.
     */
    fun saveBytes(ctx: Context, rawName: String, mimeType: String?, bytes: ByteArray, incognito: Boolean): String? {
        if (bytes.isEmpty()) return null
        ensure(ctx)
        return try {
            val mime = mimeType?.substringBefore(';')?.trim()?.takeIf { it.isNotEmpty() }
            var name = cleanName(rawName).ifEmpty { "download" }
            if (!name.contains('.') && mime != null) {
                MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)?.let { name = "$name.$it" }
            }
            val item = Item(newId(), "data:", name,
                mime?.takeIf { it != "application/octet-stream" } ?: guessMime(name), null, incognito)
            val part = partFile(ctx, item)
            part.writeBytes(bytes)
            item.dest = publish(ctx, part, item)
            part.delete()
            item.done = bytes.size.toLong()
            item.total = item.done
            item.status = "done"
            synchronized(items) { items[item.id] = item }
            save(ctx)
            DownloadService.notifyDone(ctx, item, viewIntent(ctx, item))
            name
        } catch (e: Exception) {
            null
        }
    }

    private fun guessMime(name: String): String? {
        val ext = name.substringAfterLast('.', "").lowercase()
        return if (ext.isEmpty()) null else MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
    }

    private fun launch(ctx: Context, item: Item) {
        item.status = "pending"
        item.stop = 0
        item.speed = 0
        DownloadService.kick(ctx)
        Thread({ run(ctx.applicationContext, item) }, "neon-dl-${item.id}").start()
    }

    fun list(ctx: Context): List<Map<String, Any?>> {
        ensure(ctx)
        return synchronized(items) { items.values.map { it.toMap() } }
            .sortedByDescending { (it["time"] as? Long) ?: 0L }
    }

    fun pause(ctx: Context, id: Long): Boolean {
        ensure(ctx)
        val item = synchronized(items) { items[id] } ?: return false
        if (item.status != "running" && item.status != "pending") return false
        item.stop = 1
        return true
    }

    fun resume(ctx: Context, id: Long): Boolean {
        ensure(ctx)
        val item = synchronized(items) { items[id] } ?: return false
        if (item.status != "paused" && item.status != "failed") return false
        if (item.cookie == null && !item.incognito) {
            item.cookie = try { CookieManager.getInstance().getCookie(item.url) } catch (e: Exception) { null }
        }
        launch(ctx, item)
        return true
    }

    /** Cancel: stops it and deletes the partial file (finished files stay). */
    fun cancel(ctx: Context, id: Long): Boolean {
        ensure(ctx)
        val item = synchronized(items) { items[id] } ?: return false
        if (item.status == "running" || item.status == "pending") {
            item.stop = 2
        } else if (item.status != "done") {
            partFile(ctx, item).delete()
            synchronized(items) { items.remove(id) }
            save(ctx)
        }
        return true
    }

    /** Removes it from the list; a finished file stays in Downloads. */
    fun remove(ctx: Context, id: Long): Boolean {
        ensure(ctx)
        val item = synchronized(items) { items[id] } ?: return false
        if (item.status == "running" || item.status == "pending") {
            item.stop = 2
            return true
        }
        partFile(ctx, item).delete()
        synchronized(items) { items.remove(id) }
        save(ctx)
        return true
    }

    fun open(ctx: Context, id: Long): Boolean {
        ensure(ctx)
        val item = synchronized(items) { items[id] } ?: return false
        val intent = viewIntent(ctx, item) ?: return false
        return try {
            ctx.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun viewIntent(ctx: Context, item: Item): Intent? {
        val dest = item.dest ?: return null
        val uri = try {
            if (dest.startsWith("content://")) Uri.parse(dest)
            else FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", File(dest))
        } catch (e: Exception) {
            return null
        }
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, item.mime ?: "*/*")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    }

    // ---- Worker ----

    private fun run(ctx: Context, item: Item) {
        val part = partFile(ctx, item)
        var conn: HttpURLConnection? = null
        try {
            var offset = if (part.exists()) part.length() else 0L
            if (offset != item.done) item.done = offset
            conn = (URL(item.url).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = 20_000
                readTimeout = 30_000
                setRequestProperty("Accept-Encoding", "identity")
                item.userAgent?.let { setRequestProperty("User-Agent", it) }
                item.cookie?.takeIf { it.isNotEmpty() }?.let { setRequestProperty("Cookie", it) }
                if (offset > 0) setRequestProperty("Range", "bytes=$offset-")
            }
            val code = conn.responseCode
            if (code == 416 && offset > 0 && item.total in 1..offset) {
                // Already have every byte.
            } else {
                if (code !in 200..299) throw java.io.IOException("HTTP $code")
                if (offset > 0 && code != 206) offset = 0L // no range support: restart
                item.done = offset
                val len = conn.contentLengthLong
                item.total = if (len >= 0) offset + len else -1L
                item.resumable = code == 206 ||
                    conn.getHeaderField("Accept-Ranges")?.contains("bytes", true) == true
                val type = conn.contentType?.substringBefore(';')?.trim()
                if (item.mime == null && !type.isNullOrEmpty() && type != "application/octet-stream") {
                    item.mime = type
                }
                item.status = "running"
                DownloadService.kick(ctx)
                val buf = ByteArray(64 * 1024)
                var windowStart = SystemClock.uptimeMillis()
                var windowBytes = 0L
                FileOutputStream(part, offset > 0).use { out ->
                    conn.inputStream.use { input ->
                        while (item.stop == 0) {
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            item.done += n
                            windowBytes += n
                            val now = SystemClock.uptimeMillis()
                            if (now - windowStart >= 700) {
                                item.speed = windowBytes * 1000 / (now - windowStart)
                                windowStart = now
                                windowBytes = 0
                            }
                            if (now - lastSave > 4000) save(ctx)
                        }
                    }
                }
            }
            when (item.stop) {
                1 -> { item.status = "paused"; item.speed = 0; save(ctx); return }
                2 -> {
                    part.delete()
                    synchronized(items) { items.remove(item.id) }
                    save(ctx)
                    return
                }
            }
            if (item.total > 0 && item.done < item.total) throw java.io.IOException("short read")
            item.dest = publish(ctx, part, item)
            part.delete()
            item.status = "done"
            item.total = item.done
            item.speed = 0
            save(ctx)
            DownloadService.notifyDone(ctx, item, viewIntent(ctx, item))
        } catch (e: Exception) {
            android.util.Log.w("NeonDownloads", "download ${item.id} stopped: ${e.javaClass.simpleName}")
            if (item.stop == 2) {
                part.delete()
                synchronized(items) { items.remove(item.id) }
            } else {
                item.status = if (item.stop == 1) "paused" else "failed"
            }
            item.speed = 0
            save(ctx)
        } finally {
            try { conn?.disconnect() } catch (e: Exception) { /* ignore */ }
            DownloadService.kick(ctx)
        }
    }

    private fun publish(ctx: Context, part: File, item: Item): String {
        if (Build.VERSION.SDK_INT >= 29) {
            val resolver = ctx.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, item.name)
                put(MediaStore.Downloads.MIME_TYPE, item.mime ?: "application/octet-stream")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw java.io.IOException("MediaStore insert failed")
            try {
                resolver.openOutputStream(uri)?.use { out -> part.inputStream().use { it.copyTo(out) } }
                    ?: throw java.io.IOException("no stream")
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            return uri.toString()
        }
        val dir = ctx.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: File(ctx.filesDir, "Download")
        if (!dir.exists()) dir.mkdirs()
        var target = File(dir, item.name)
        val base = item.name.substringBeforeLast('.', item.name)
        val ext = item.name.substringAfterLast('.', "").let { if (it.isEmpty()) "" else ".$it" }
        var i = 1
        while (target.exists()) target = File(dir, "$base ($i)$ext").also { i++ }
        part.inputStream().use { input -> target.outputStream().use { input.copyTo(it) } }
        return target.absolutePath
    }
}

/** Keeps downloads running in the background with a progress notification. */
class DownloadService : Service() {
    companion object {
        private const val CHANNEL = "downloads"
        private const val ONGOING_ID = 4101
        @Volatile private var running = false

        fun kick(ctx: Context) {
            val active = Downloads.active().isNotEmpty()
            if (active && !running) {
                try {
                    val i = Intent(ctx, DownloadService::class.java)
                    if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
                    running = true
                } catch (e: Exception) {
                    // Background start not allowed: the threads still run while the app lives.
                }
            }
        }

        fun channel(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 26) {
                val nm = ctx.getSystemService(NotificationManager::class.java)
                if (nm.getNotificationChannel(CHANNEL) == null) {
                    nm.createNotificationChannel(
                        NotificationChannel(CHANNEL, "Downloads", NotificationManager.IMPORTANCE_LOW)
                    )
                }
            }
        }

        fun notifyDone(ctx: Context, item: Downloads.Item, view: Intent?) {
            try {
                channel(ctx)
                val b = NotificationCompat.Builder(ctx, CHANNEL)
                    .setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setContentTitle(item.name)
                    .setContentText("Download complete")
                    .setAutoCancel(true)
                if (view != null) {
                    b.setContentIntent(
                        PendingIntent.getActivity(
                            ctx, (item.id % Int.MAX_VALUE).toInt(), view,
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                        )
                    )
                }
                ctx.getSystemService(NotificationManager::class.java)
                    .notify((item.id % 100000).toInt() + 5000, b.build())
            } catch (e: Exception) {
                // Notifications off.
            }
        }
    }

    private val handler = android.os.Handler(android.os.Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            val active = Downloads.active()
            if (active.isEmpty()) {
                running = false
                ServiceCompat.stopForeground(this@DownloadService, ServiceCompat.STOP_FOREGROUND_REMOVE)
                stopSelf()
                return
            }
            getSystemService(NotificationManager::class.java).notify(ONGOING_ID, build(active))
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        channel(this)
        running = true
        val n = build(Downloads.active())
        try {
            ServiceCompat.startForeground(
                this, ONGOING_ID, n,
                if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC else 0
            )
        } catch (e: Exception) {
            running = false
            stopSelf()
            return START_NOT_STICKY
        }
        handler.removeCallbacks(tick)
        handler.post(tick)
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        Downloads.active().forEach { it.stop = 1 }
        running = false
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        running = false
        super.onDestroy()
    }

    private fun build(active: List<Downloads.Item>): Notification {
        val done = active.sumOf { it.done }
        val total = active.sumOf { if (it.total > 0) it.total else 0L }
        val known = active.isNotEmpty() && active.all { it.total > 0 }
        val title = if (active.size == 1) active[0].name else "${active.size} downloads"
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val b = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, if (known && total > 0) (done * 100 / total).toInt() else 0, !known)
        if (launch != null) {
            b.setContentIntent(PendingIntent.getActivity(this, 0, launch, PendingIntent.FLAG_IMMUTABLE))
        }
        return b.build()
    }
}
