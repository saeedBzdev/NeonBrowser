package com.saeedbz.neonbrowser

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.os.SystemClock
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Local password manager. The whole vault (sites, usernames, passwords) is
 * one AES-256-GCM blob in private SharedPreferences, keyed by a
 * non-exportable Android Keystore key. Nothing is synced or logged.
 * Revealing a password in the UI needs device authentication first
 * ([markAuthenticated] opens a 30 s window for [reveal] and [copy], so a
 * second tap right after does not prompt again). Filling a login form is
 * never automatic: the page's main frame gets a suggestion and the
 * password is filled only after the user taps it, and only into a page
 * whose origin (scheme, host, port) is exactly the saved one.
 */
object Passwords {
    private const val ALIAS = "neon_passwords_v1"
    private const val PREFS = "neon_passwords"
    private const val AUTH_WINDOW_MS = 30_000L
    private const val CLIP_CLEAR_MS = 60_000L
    private const val CLIP_LABEL = "NeonBrowser password"

    class Entry(
        val id: Long,
        var origin: String,
        var username: String,
        var password: String,
        val created: Long,
        var updated: Long
    ) {
        val host: String get() = siteOf(origin)
        fun toJson(): JSONObject = JSONObject().put("id", id).put("o", origin)
            .put("u", username).put("p", password).put("c", created).put("m", updated)
    }

    private var cache: MutableList<Entry>? = null
    @Volatile private var authUntil = 0L

    fun siteOf(url: String): String {
        val h = (Uri.parse(url).host ?: url).lowercase()
        return if (h.startsWith("www.")) h.substring(4) else h
    }

    fun originOf(url: String): String {
        val u = Uri.parse(url)
        return "${u.scheme ?: "https"}://${(u.host ?: "").lowercase()}"
    }

    /**
     * Exact web origin of [url]: lowercase scheme://host, plus :port when it
     * is not the scheme's default ("" when there is no http(s) host). Same
     * shape as JavaScript's location.origin, so both sides compare equal.
     */
    fun exactOrigin(url: String): String {
        val u = Uri.parse(url)
        val scheme = (u.scheme ?: "").lowercase()
        val host = (u.host ?: "").lowercase()
        if (host.isEmpty() || (scheme != "https" && scheme != "http")) return ""
        val port = u.port
        val def = if (scheme == "https") 443 else 80
        return if (port == -1 || port == def) "$scheme://$host" else "$scheme://$host:$port"
    }

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(
                ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    private fun encrypt(plain: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key())
        val ct = c.doFinal(plain.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(c.iv + ct, Base64.NO_WRAP)
    }

    private fun decrypt(blob: String): String {
        val raw = Base64.decode(blob, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, raw, 0, 12))
        return String(c.doFinal(raw, 12, raw.size - 12), Charsets.UTF_8)
    }

    @Synchronized
    private fun all(ctx: Context): MutableList<Entry> {
        cache?.let { return it }
        val out = ArrayList<Entry>()
        try {
            val blob = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("vault", null)
            if (!blob.isNullOrEmpty()) {
                val arr = JSONArray(decrypt(blob))
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    out.add(
                        Entry(
                            o.getLong("id"), o.getString("o"), o.optString("u"), o.optString("p"),
                            o.optLong("c"), o.optLong("m")
                        )
                    )
                }
            }
        } catch (e: Exception) {
            // Unreadable vault (key lost on a restore, or a Keystore error).
            // Keep the old blob aside instead of letting the next save
            // overwrite it, so a transient error never wipes the vault.
            android.util.Log.w("NeonPasswords", "vault unreadable: ${e.javaClass.simpleName}")
            try {
                val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                val blob = prefs.getString("vault", null)
                if (!blob.isNullOrEmpty()) {
                    prefs.edit().putString("vault_unreadable_${System.currentTimeMillis()}", blob)
                        .remove("vault").apply()
                }
            } catch (e2: Exception) {
                android.util.Log.w("NeonPasswords", "could not keep unreadable vault", e2)
            }
        }
        cache = out
        return out
    }

    @Synchronized
    private fun persist(ctx: Context) {
        val arr = JSONArray()
        all(ctx).forEach { arr.put(it.toJson()) }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("vault", encrypt(arr.toString())).apply()
    }

    /** Sites and usernames only; passwords never leave without auth. */
    @Synchronized
    fun list(ctx: Context): List<Map<String, Any?>> = all(ctx).map {
        mapOf(
            "id" to it.id, "origin" to it.origin, "site" to it.host,
            "username" to it.username, "updated" to it.updated
        )
    }

    /** Logins saved for exactly this page origin (no subdomain or scheme mixing). */
    @Synchronized
    fun forUrl(ctx: Context, url: String): List<Entry> {
        val origin = exactOrigin(url)
        if (origin.isEmpty()) return emptyList()
        return all(ctx).filter { exactOrigin(it.origin) == origin }
    }

    /** 0 = new, 1 = update of an existing username, -1 = already saved as is. */
    @Synchronized
    fun status(ctx: Context, url: String, username: String, password: String): Int {
        val match = forUrl(ctx, url).firstOrNull { it.username == username } ?: return 0
        return if (match.password == password) -1 else 1
    }

    @Synchronized
    fun save(ctx: Context, url: String, username: String, password: String) {
        val now = System.currentTimeMillis()
        val list = all(ctx)
        val origin = exactOrigin(url)
        if (origin.isEmpty()) return
        val existing = list.firstOrNull { exactOrigin(it.origin) == origin && it.username == username }
        if (existing != null) {
            existing.password = password
            existing.updated = now
        } else {
            list.add(Entry(now, origin, username, password, now, now))
        }
        persist(ctx)
    }

    @Synchronized
    fun update(ctx: Context, id: Long, username: String, password: String?): Boolean {
        val e = all(ctx).firstOrNull { it.id == id } ?: return false
        e.username = username
        if (password != null) e.password = password
        e.updated = System.currentTimeMillis()
        persist(ctx)
        return true
    }

    @Synchronized
    fun delete(ctx: Context, id: Long): Boolean {
        val removed = all(ctx).removeAll { it.id == id }
        if (removed) persist(ctx)
        return removed
    }

    @Synchronized
    fun byId(ctx: Context, id: Long): Entry? = all(ctx).firstOrNull { it.id == id }

    fun markAuthenticated() {
        authUntil = SystemClock.elapsedRealtime() + AUTH_WINDOW_MS
    }

    fun authValid(): Boolean = SystemClock.elapsedRealtime() <= authUntil

    /** The password, only within the window opened by device auth. */
    fun reveal(ctx: Context, id: Long): String? {
        if (!authValid()) return null
        return byId(ctx, id)?.password
    }

    /**
     * Copies the password (only within the auth window). The clip is marked
     * sensitive (Android 13+ hides it from the clipboard preview) and is
     * cleared after a minute if it is still ours.
     */
    fun copy(ctx: Context, id: Long): Boolean {
        val pw = reveal(ctx, id) ?: return false
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return false
        val clip = ClipData.newPlainText(CLIP_LABEL, pw)
        clip.description.extras = PersistableBundle().apply {
            if (Build.VERSION.SDK_INT >= 33) {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            } else {
                putBoolean("android.content.extra.IS_SENSITIVE", true)
            }
        }
        cm.setPrimaryClip(clip)
        val app = ctx.applicationContext
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                val c = app.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                val ours = c.primaryClipDescription?.label == CLIP_LABEL &&
                    c.primaryClip?.getItemAt(0)?.text?.toString() == pw
                if (ours) {
                    if (Build.VERSION.SDK_INT >= 28) c.clearPrimaryClip()
                    else c.setPrimaryClip(ClipData.newPlainText("", ""))
                }
            } catch (e: Exception) {
                // Clipboard not readable from the background: leave it.
            }
        }, CLIP_CLEAR_MS)
        return true
    }
}
