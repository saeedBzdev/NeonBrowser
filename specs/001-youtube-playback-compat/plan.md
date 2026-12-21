# Implementation Plan: YouTube Playback Compatibility Mode

**Branch**: `v1.0.3` | **Spec**: [spec.md](./spec.md)

## Summary
Add a `SiteCompat` classifier and make `BrowserTab` treat YouTube pages (and YouTube
frames/hosts) as a stock WebView: no request interception, 3P cookies on, stock UA,
no app scripts. Verify on a temporary CI emulator workflow; deliver a signed release
APK 1.0.3+9.

## Technical Context
Flutter 3 (stable) + Kotlin, Android System WebView, androidx.webkit. Build: GitHub
Actions only. Testing: CDP probe on an API 35 emulator (temporary workflow).

## Constitution Check
- I signing: release build uses repo-secret keystore; cert prefix checked (99829e32). PASS
- II CI-only: yes; temporary `yt-debug.yml` removed before final commit. PASS
- III no main/tags: push to `v1.0.3` only. PASS
- IV privacy: relaxation limited to YouTube hosts, documented in README. PASS (justified)
- V no silent failure: new code logs caught exceptions. PASS
- VI analyze: CI analyze fails on errors. PASS
- VII minimal: other sites untouched. PASS

## Design
- `SiteCompat.kt`: `isCompatPage(host)`, `isCompatUrl(url)`, `isYouTubeHost(host)`,
  `leaveAlone(pageHost, host, headers)` (Referer check for embeds), `guardScript(js)`.
- `BrowserTab`: replace `stockUa` with `compat`; `syncSiteModeFor(url)` switches UA and
  `setAcceptThirdPartyCookies` (called from load, shouldOverrideUrlLoading,
  onPageStarted, setDesktop). `shouldInterceptRequest` returns null when
  `leaveAlone`. `onPageFinished` skips PASSWORD_WATCH / FITS_CHECK on compat pages.
  Anti-fingerprint document-start script wrapped in a hostname guard.
  `shouldUpgrade` skips compat hosts.
- `Speed.warm`: no prefetch for compat hosts.

## Risks
- Ads/trackers load on YouTube (by design, documented).
- Embedded-player detection relies on the Referer header (strict referrer policies
  may hide it; YouTube host requests are still left alone).
