# Tasks: YouTube Playback Compatibility Mode

**Input**: spec.md, plan.md in `specs/001-youtube-playback-compat/`

## Phase 1: Setup
- [x] T001 Audit request/page handling in `android/app/src/main/kotlin/com/saeedbz/neonbrowser/` (BrowserTab, Speed, TrackerBlocker, Doh/DohProxy, Scripts, UserScripts, Browser, MainActivity) and collect evidence from earlier emulator probes

## Phase 2: Foundational
- [x] T002 Create `SiteCompat.kt` (page/media host lists, Referer-based embed check, JS guard)

## Phase 3: User Story 1 - Watch a YouTube video (P1)
- [x] T003 [US1] Replace `stockUa` with `compat` mode and `syncSiteModeFor()` in `BrowserTab.kt`
- [x] T004 [US1] Third-party cookies allowed in compat mode (`applyThirdPartyCookies()`), reverted on leave
- [x] T005 [US1] `shouldInterceptRequest` returns null via `SiteCompat.leaveAlone()`
- [x] T006 [US1] Skip PASSWORD_WATCH / FITS_CHECK on compat pages; guard ANTI_FINGERPRINT by hostname
- [x] T007 [US1] `shouldUpgrade()` skips compat hosts; `Speed.warm()` never prefetches them
- [x] T008 [US1] README note on compatibility mode
## Phase 4: User Story 2 - Embedded players (P2)
- [x] T009 [US2] Referer/YouTube-host check in `leaveAlone()` covers embeds in other sites

## Phase 5: Verification & Delivery
- [x] T010 Temporary emulator workflow `.github/workflows/yt-debug.yml` + `.github/scripts/ytprobe.py` probing watch, embed, other site
- [x] T011 Run emulator probe on CI; record result in this file
  - Run 50759878475 (commit 8a20da3, API 35 emulator, WARP egress): on m.youtube.com and
    youtube-nocookie.com the tab used the stock WebView UA with full client hints, no app
    scripts were present (`__neonPwW`/`__neonFp` absent), and `googleads.g.doubleclick.net/pagead/id`
    and `static.doubleclick.net/instream/ad_status.js` returned 200. In 1.0.3+8 runs, `pagead/id` failed with a
    CORS `MissingAllowOriginHeader` error caused by the blocker's empty response. On Wikipedia the Chrome-like UA,
    password watcher and blocker were back. The player response was still `LOGIN_REQUIRED`
    ("Sign in to confirm you're not a bot") because of the emulator's egress, so playback itself was not verified.
- [x] T012 Remove temporary workflow; release build on CI (analyze + signed APK)
- [x] T013 Verify v2 cert SHA-256 prefix 99829e32; copy APK to `/workspace/work/NeonBrowser-v1.0.3.apk`
  - CI run 50761451587 (commit 626876b): v2 cert 99829e32…7c28 (matches cert.pem); APK 20,810,474 bytes
