# Plan: Password Bridge Hardening (003)

## Native (Kotlin)
- `BrowserTab.kt`: replace `addJavascriptInterface(PwBridge(), "__neonPw")` with
  `installPasswordBridge()` → `WebViewCompat.addWebMessageListener(webView, <random name>,
  setOf("*"), listener)`. The listener (`onPwMessage`) requires `isMainFrame`,
  `exactOrigin(sourceOrigin) == exactOrigin(webView.url)`, `msg.t == pwToken`.
  `pwToken` rotates in `onPageStarted`. Messages: `{k:"submit",u,p,t}`, `{k:"ready",t}`.
- `ready` → `suggestFill(origin)` emits `pwSuggest` (ids + usernames) once per page;
  `onPageStarted` emits `pwSuggestClear`. Old `autofill()` / `pwChoose` removed.
- `fill(credId)` (from `pwFill`): requires current origin == suggestion origin and the
  entry's exact origin; injects `Scripts.passwordFill(origin, user, pass)`.
- `Scripts.kt`: `PASSWORD_WATCH` → `passwordWatch(bridge, token, origin)` (main frame,
  origin check, captures `postMessage` and deletes the global); `passwordFill` checks
  `window.top === window && location.origin === O`.
- `Passwords.kt`: `exactOrigin()`; `forUrl`/`save` match on it. Vault format untouched.

## Flutter
- `browser.dart`: `pwSuggest`/`pwSuggestClear` events → `_PwSuggestion` state → glass
  "Fill password · user" chip under the top bar (with ×). Tap: one account fills, several
  open the existing account menu.
- `i18n.dart`: `fillPassword`, updated passwords setting hint.

## Release
- `pubspec.yaml` 1.0.3+10, README. CI build on push to `v1.0.3`, release-key cert check.
