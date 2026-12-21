# Implementation Plan: Code-Review Fixes for 1.0.3+9

**Branch**: `v1.0.3` | **Spec**: [spec.md](./spec.md)

## Constitution Check
I–III unchanged process (CI-only, signed, v1.0.3 only) PASS; IV no privacy change
PASS; V adds logging to touched catches PASS; VI analyze becomes a real gate PASS;
VII each fix is local and low-risk PASS.

## Changes
| Area | File | Change |
|---|---|---|
| Lifecycle | MainActivity.kt, Browser.kt | detach on destroy unless config change; attach drops foreign tabs; answer pending file chooser |
| Fullscreen | MainActivity.kt, BrowserTab.kt | hide/show system bars (WindowInsetsControllerCompat); exit fullscreen in `destroy()`; reject when not shown |
| WebView after destroy | BrowserTab.kt | `destroyed` flag guards posted JS; remove pending password-offer callback |
| Downloads | Downloads.kt | `newId()` (AtomicLong, monotonic); `save()` under a lock; log failures |
| Passwords | Passwords.kt | keep unreadable vault blob aside, log |
| CI | .github/workflows/build.yml | strict analyze; push trigger for `v1.0.3` |

## Not changed (risky or by design) — reported
- DohProxy tunnels use `soTimeout = 30s` on the client socket: long idle HTTP/2
  connections through the DoH proxy get closed (Chromium reconnects). Changing proxy
  pumping is riskier than the symptom.
- `__neonPw` JavaScript interface is exposed to every frame without a token (a hostile
  iframe can trigger a "save password?" offer for the top site, or an autofill into the
  top frame of a matching site). Fix needs a token like the userscript bridge.
- Autofill fills on page load without a user gesture (Chrome waits for a tap).
- DownloadService `running` flag race (kick during stop) can leave a download without
  the foreground notification until the next kick.
- Download/start and settings I/O on the main thread (small files).
- TrackerVpnService: IPv4-only, no foreground notification (VPN services are exempt),
  START_STICKY after a failed `establish()`.
- GM_xmlhttpRequest answers only the main frame (documented limitation).
