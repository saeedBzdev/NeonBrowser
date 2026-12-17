package com.saeedbz.neonbrowser

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.webkit.CookieManager
import android.webkit.URLUtil

/**
 * Downloads through Android's DownloadManager (system notification,
 * resumable, survives the app). Files land in Downloads/ on Android 10+
 * (no storage permission needed) and in the app's own external Downloads
 * folder on Android 7-9.
 */
object Downloads {

    private fun manager(ctx: Context): DownloadManager =
        ctx.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager

    /** Returns the file name, or null when the URL can't be downloaded. */
    fun start(
        ctx: Context,
        url: String,
        userAgent: String?,
        contentDisposition: String?,
        mimeType: String?,
        cookies: CookieManager?
    ): String? {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return null
        return try {
            val name = URLUtil.guessFileName(url, contentDisposition, mimeType)
            val uri = Uri.parse(url)
            val request = DownloadManager.Request(uri)
                .setTitle(name)
                .setDescription(uri.host ?: "")
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                )
            if (!mimeType.isNullOrEmpty()) request.setMimeType(mimeType)
            val cookie = cookies?.getCookie(url)
            if (!cookie.isNullOrEmpty()) request.addRequestHeader("Cookie", cookie)
            if (!userAgent.isNullOrEmpty()) request.addRequestHeader("User-Agent", userAgent)
            if (Build.VERSION.SDK_INT >= 29) {
                request.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
            } else {
                request.setDestinationInExternalFilesDir(ctx, Environment.DIRECTORY_DOWNLOADS, name)
            }
            manager(ctx).enqueue(request)
            name
        } catch (e: Exception) {
            null
        }
    }

    /** This app's downloads, newest first. */
    fun list(ctx: Context): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        try {
            manager(ctx).query(DownloadManager.Query())?.use { c ->
                val idCol = c.getColumnIndex(DownloadManager.COLUMN_ID)
                val titleCol = c.getColumnIndex(DownloadManager.COLUMN_TITLE)
                val statusCol = c.getColumnIndex(DownloadManager.COLUMN_STATUS)
                val doneCol = c.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                val totalCol = c.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
                val mimeCol = c.getColumnIndex(DownloadManager.COLUMN_MEDIA_TYPE)
                val timeCol = c.getColumnIndex(DownloadManager.COLUMN_LAST_MODIFIED_TIMESTAMP)
                val uriCol = c.getColumnIndex(DownloadManager.COLUMN_URI)
                while (c.moveToNext()) {
                    val status = if (statusCol >= 0) c.getInt(statusCol) else 0
                    out.add(
                        mapOf(
                            "id" to (if (idCol >= 0) c.getLong(idCol) else 0L),
                            "title" to (if (titleCol >= 0) c.getString(titleCol) else null),
                            "status" to when (status) {
                                DownloadManager.STATUS_SUCCESSFUL -> "done"
                                DownloadManager.STATUS_FAILED -> "failed"
                                DownloadManager.STATUS_PAUSED -> "paused"
                                DownloadManager.STATUS_PENDING -> "pending"
                                else -> "running"
                            },
                            "done" to (if (doneCol >= 0) c.getLong(doneCol) else 0L),
                            "total" to (if (totalCol >= 0) c.getLong(totalCol) else -1L),
                            "mime" to (if (mimeCol >= 0) c.getString(mimeCol) else null),
                            "time" to (if (timeCol >= 0) c.getLong(timeCol) else 0L),
                            "url" to (if (uriCol >= 0) c.getString(uriCol) else null)
                        )
                    )
                }
            }
        } catch (e: Exception) {
            // Empty list.
        }
        out.sortByDescending { (it["time"] as? Long) ?: 0L }
        return out
    }

    fun open(ctx: Context, id: Long): Boolean {
        return try {
            val dm = manager(ctx)
            val uri = dm.getUriForDownloadedFile(id) ?: return false
            val mime = dm.getMimeTypeForDownloadedFile(id) ?: "*/*"
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            ctx.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }

    fun remove(ctx: Context, id: Long): Boolean =
        try {
            manager(ctx).remove(id) > 0
        } catch (e: Exception) {
            false
        }
}
