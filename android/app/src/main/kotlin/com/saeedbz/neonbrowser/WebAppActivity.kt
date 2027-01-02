package com.saeedbz.neonbrowser

import android.annotation.SuppressLint
import android.os.Bundle
import android.view.ViewGroup
import android.view.Window
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient

/**
 * Feature 8: a lightweight, chrome-less fullscreen WebView for sites the
 * user pinned to the home screen ("Add to Home screen"). No address bar,
 * no tabs: Back closes the activity, everything else behaves like a normal
 * page. Storage (cookies, cache, site data) is the default profile's — the
 * same data the main browser uses for normal tabs, so logins carry over;
 * private-tab data is never touched.
 */
class WebAppActivity : android.app.Activity() {

    private var webView: WebView? = null

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val url = intent?.getStringExtra("url").takeUnless { it.isNullOrEmpty() }
        if (url == null) {
            finish()
            return
        }
        requestWindowFeature(Window.FEATURE_NO_TITLE)
        // v1.2-verify: the shortcut can launch this activity directly,
        // without MainActivity — load the persisted config (text zoom etc.)
        // from prefs ourselves.
        BrowserConfig.load(getSharedPreferences(BrowserConfig.PREFS, MODE_PRIVATE))
        val wv = WebView(this)
        webView = wv
        setContentView(
            wv,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        try {
            val s = wv.settings
            s.javaScriptEnabled = true
            s.domStorageEnabled = true
            s.mediaPlaybackRequiresUserGesture = false
            s.loadWithOverviewMode = true
            s.useWideViewPort = true
            s.cacheMode = WebSettings.LOAD_DEFAULT
            // v1.2-verify: the web-app WebView follows the text-size setting
            // too (BrowserConfig is loaded by MainActivity/Browser before
            // the shortcut launches).
            s.textZoom = BrowserConfig.textZoom
            wv.webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(
                    view: WebView,
                    request: android.webkit.WebResourceRequest
                ): Boolean {
                    // Stay in the web app for http(s); other schemes open
                    // their app and close this one.
                    val scheme = request.url.scheme?.lowercase()
                    if (scheme == "http" || scheme == "https") return false
                    try {
                        startActivity(
                            android.content.Intent(android.content.Intent.ACTION_VIEW, request.url)
                        )
                    } catch (e: Exception) {
                        // no app for this scheme: just stay here
                    }
                    return true
                }
            }
            wv.loadUrl(url)
        } catch (e: Exception) {
            // Fail-open: an unusable WebView still closes cleanly.
            finish()
        }
    }

    override fun onBackPressed() {
        // Back goes back in the web history; with nothing behind, close the app view.
        val v = webView
        if (v != null && v.canGoBack()) {
            v.goBack()
        } else {
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        webView?.let {
            try {
                (it.parent as? ViewGroup)?.removeView(it)
                it.stopLoading()
                it.destroy()
            } catch (e: Exception) {
                // ignore
            }
        }
        webView = null
        super.onDestroy()
    }
}
