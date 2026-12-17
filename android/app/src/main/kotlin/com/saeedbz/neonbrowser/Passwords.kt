package com.saeedbz.neonbrowser

import android.content.Context
import android.net.Uri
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
 * ([markAuthenticated] opens a 60 s window for [reveal]); autofill into the
 * matching site does not.
 */
object Passwords {
    private const val ALIAS = "neon_passwords_v1"
    private const val PREFS = "neon_passwords"
    private const val AUTH_WINDOW_MS = 60_000L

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
            // Unreadable vault (key lost on a restore): start empty.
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

    @Synchronized
    fun forUrl(ctx: Context, url: String): List<Entry> {
        val site = siteOf(url)
        val https = url.startsWith("https://")
        if (site.isEmpty()) return emptyList()
        return all(ctx).filter { it.host == site && (https || it.origin.startsWith("http://")) }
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
        val site = siteOf(url)
        val existing = list.firstOrNull { it.host == site && it.username == username }
        if (existing != null) {
            existing.password = password
            existing.updated = now
        } else {
            list.add(Entry(now, originOf(url), username, password, now, now))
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

    /** The password, only within the window opened by device auth. */
    fun reveal(ctx: Context, id: Long): String? {
        if (SystemClock.elapsedRealtime() > authUntil) return null
        return byId(ctx, id)?.password
    }
}
