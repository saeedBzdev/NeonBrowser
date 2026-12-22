# Implementation Plan: 004-page-translation (1.0.4+11)

## Native (Kotlin)
- `Translator.kt`: POST `translate_a/t?client=gtx&sl=auto&tl=XX`, one `q` per segment
  (≤4 500 chars / ≤120 segments per request), source-language vote, `detect()`;
  2-thread executor; language-code normalisation (iw→he, zh-TW→zh, …).
- `TranslateScripts.kt`: `PROBE` (lang, script, letters, sample); `start()` installs a
  non-configurable page object under a random per-tab name with `collect` / `apply` /
  `restore`, segment table, WeakMaps, MutationObserver, `dir="auto"` handling.
- `BrowserTab.kt`: `translate(target, manual)`, `showOriginal()`, `trPump()` loop with
  run/generation counters (stale answers dropped on navigation / restore), page-text
  cap, `maybeOfferTranslation()` after `onPageFinished` (not compat, not incognito).
- `Browser.kt`: `translate` / `translateRestore` methods. `BrowserConfig`: offer flag,
  always set, never-sites set.
- `UserScripts.kt` / `Scripts.kt`: `@resource` download + cache (`.res.json`), GM
  resource API, `GM_get/set/deleteValues`, x.com ↔ twitter.com match alias, version
  `1.0.4` in `GM_info`.

## Flutter
- `main.dart`: settings + `BrowserTab.translateState`; `started` forwarded to events.
- `browser.dart`: ⋯ menu item, offer chip + options menu, toasts.
- `settings_page.dart`: Translation group. `web_bridge.dart`: bridge + `translatableUrl`.
- `extensions_page.dart`: nine catalog entries. `i18n.dart`: EN + FA strings.

## Release
`pubspec.yaml` 1.0.4+11; CI (`build.yml`, workflow_dispatch on `feature/translate`)
signs with the release keystore from secrets.
