# Tasks: Code-Review Fixes for 1.0.3+9

## Phase 1: Review
- [x] T001 Review Kotlin sources: BrowserTab, Browser, MainActivity, Passwords, Downloads/DownloadService, TrackerVpnService, UserScripts, Scripts, Speed, DohProxy, AndroidManifest.xml
- [x] T002 Review Dart settings persistence (`lib/main.dart` AppSettings) and font setting (UiFont, pubspec fonts)

## Phase 2: User Story 1 - Lifecycle (P1)
- [x] T003 [US1] `MainActivity.onDestroy`: `Browser.detach()` unless `isChangingConfigurations`; answer pending file chooser
- [x] T004 [US1] `Browser.attach`: destroy tabs that belong to a previous activity

## Phase 3: User Story 2 - Fullscreen (P1)
- [x] T005 [US2] Immersive system bars in `showFullscreen`/`hideFullscreen` (MainActivity.kt)
- [x] T006 [US2] `BrowserTab.destroy()` exits fullscreen; `onShowCustomView` handles failure/destroyed tab
- [x] T007 [US2] `destroyed` flag guards posted `evaluateJavascript` calls

## Phase 4: User Story 3 - Downloads (P2)
- [x] T008 [US3] Unique monotonic download ids (`Downloads.newId()`)
- [x] T009 [US3] Serialized `save()`; log load/save/worker failures

## Phase 5: User Story 4 - Passwords (P2)
- [x] T010 [US4] Keep unreadable vault aside instead of overwriting it

## Phase 6: User Story 5 - CI gate (P1)
- [x] T011 [US5] `build.yml`: `flutter analyze --no-fatal-infos --no-fatal-warnings` (no `|| true`)
- [x] T012 [US5] Run CI; fix any analyzer errors / Kotlin compile errors it reports
  - Run 50759878485: analyze reported 0 errors (1 warning: unused `_barCompact` in lib/browser.dart, removed; 4 infos: Flutter 3.47 deprecations of material/cupertino imports, left as is). Release build compiled.
- [x] T013 Bump `pubspec.yaml` to 1.0.3+9; README build line
