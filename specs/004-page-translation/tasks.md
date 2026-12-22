# Tasks: Page Translation and Nine More Neon Extensions (1.0.4+11)

## Phase 1: Translator core (US1, US2)
- [x] T001 [US1] `Translator.kt`: free Google endpoint from Kotlin, batching, source detection
- [x] T002 [US1] `TranslateScripts.kt`: page-side collect/apply/restore under a random per-tab name
- [x] T003 [US1] `BrowserTab.translate()` / `showOriginal()` / `trPump()`; `Browser.kt` methods
- [x] T004 [US2] MutationObserver queue + 1.5 s poll while translated; 400k-char page cap
- [x] T005 [US1] Disabled on YouTube compat domains, file://, data:/about: and app pages; needs JavaScript

## Phase 2: Offer and settings (US3, US4, US5)
- [x] T006 [US3] Language probe after load; sample-based detection only when `lang` is missing/inconsistent
- [x] T007 [US3] Offer chip (Translate / Always / Never language / Never site); never on private tabs
- [x] T008 [US4] Settings › Translation: target (default UI language), offer switch, lists, reset
- [x] T009 [US5] RTL: `dir="auto"` on translated blocks (not flex/grid), `<html lang>`; undone on restore
- [x] T010 EN + FA strings

## Phase 3: Neon Extensions (US6)
- [x] T011 [US6] Nine catalog entries (19 total), off by default, EN + FA descriptions; M3U8 (608269) left out
- [x] T012 [US6] `@resource` support (download, cache, `GM_getResourceText/URL`, `GM_info.script.resources`)
- [x] T013 [US6] `GM_getValues/GM_setValues/GM_deleteValues` (+ `GM.*`) passed to scripts
- [x] T014 [US6] x.com alias for twitter.com-only `@match` rules
- [x] T015 [US6] jsdom smoke run of all nine scripts in the real GM prelude (load without errors, menu commands registered)

## Phase 4: Review and release
- [x] T016 Code review of new code (see review notes below); `flutter analyze` clean of warnings
- [x] T017 Bump `pubspec.yaml` to 1.0.4+11; README
- [x] T018 CI run on `feature/translate` green (analyze + release build), APK cert SHA-256 starts with 99829e32
  - Run 50991344094 (commit fc46342; attempt 1 failed on a Maven Central 429 while resolving Gradle plugins, attempt 2 green): analyze passed, release build OK; APK 1.0.4 (11), 20 828 362 bytes, v2 cert 99829e32…7c28 = release key

## Review notes
- Stale async answers: every evaluateJavascript / network callback checks the run and
  page generation counters and `destroyed`, so a navigation or Show original never
  receives an older batch.
- Privacy: no sample is sent for never-sites, private tabs, YouTube or non-http pages;
  translation requests carry no cookies or referrer.
- Page cannot reach the app through the translator (no bridge; the app pulls and pushes).
- Reset of the lists now re-applies native settings for all three lists.
- Known limits: inline-split sentences are translated piecewise (one request per text
  node); polling continues while a translated tab is in the background (cheap
  evaluateJavascript every 1.5 s).
