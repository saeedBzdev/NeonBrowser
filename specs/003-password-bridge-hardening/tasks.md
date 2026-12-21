# Tasks: Password Bridge Hardening for 1.0.3+10

## Phase 1: Bridge (US1)
- [x] T001 [US1] Remove `addJavascriptInterface(PwBridge(), "__neonPw")`; add `installPasswordBridge()` (WebMessageListener, random object name)
- [x] T002 [US1] `onPwMessage`: main frame + exact source origin + per-page token checks
- [x] T003 [US1] Rotate `pwToken` in `onPageStarted`; `Scripts.passwordWatch(bridge, token, origin)` injected only via main-frame `evaluateJavascript`

## Phase 2: Tap to fill (US2)
- [x] T004 [US2] Replace `autofill()` with `suggestFill()` → `pwSuggest` event; `pwSuggestClear` on page start
- [x] T005 [US2] Flutter "Fill password" chip in `lib/browser.dart`; strings in `lib/i18n.dart`

## Phase 3: Exact origin (US3)
- [x] T006 [US3] `Passwords.exactOrigin`; `forUrl`/`save` on exact origin
- [x] T007 [US3] `fill()` origin re-check; `Scripts.passwordFill` checks `location.origin` and top frame

## Phase 4: Release (US4)
- [x] T008 Bump `pubspec.yaml` to 1.0.3+10; README
- [x] T009 CI run on `v1.0.3` green (analyze + release build), APK cert SHA-256 starts with 99829e32
  - Run 50767490739 (commit 94323c0): analyze passed, release build OK; APK 1.0.3 (10), v2 cert 99829e32…7c28 = release key
