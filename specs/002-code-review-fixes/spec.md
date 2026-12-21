# Feature Specification: Code-Review Fixes for 1.0.3+9

**Feature Branch**: `v1.0.3` (spec id `002-code-review-fixes`)
**Created**: 2026-12-21
**Status**: Implemented
**Input**: "Review the Kotlin and Dart sources (BrowserTab, MainActivity, biometric/password
code, downloads/uploads, fullscreen video, tracker VPN, Neon Extensions/GM shim, font
setting, settings persistence) for crashes, lifecycle bugs, leaks, races, thread misuse,
manifest problems and swallowed exceptions. Fix real, low-risk bugs; list risky ones.
Make CI analyze fail on errors and fix them."

## User Scenarios & Testing

### User Story 1 - Stable app lifecycle (P1)
When Android destroys and recreates the activity while the process lives, tabs work
and nothing points at the dead activity.
**Acceptance**: `MainActivity.onDestroy` detaches the browser unless it is a
configuration change; `Browser.attach` never reuses tabs created for another activity.

### User Story 2 - Fullscreen video (P1)
Fullscreen video hides the system bars, restores them on exit, and closing a tab
while fullscreen does not leave a black view on top of the app.

### User Story 3 - Reliable downloads (P2)
Two downloads started at the same millisecond do not overwrite each other; the
downloads list file is never written by two threads at once.

### User Story 4 - Password vault safety (P2)
A Keystore/decrypt error never lets the next save overwrite (wipe) the encrypted vault.

### User Story 5 - CI quality gate (P1)
`flutter analyze` fails the CI build on errors (not on warnings/infos).

## Requirements
- **FR-001** Activity lifecycle fix (US1).
- **FR-002** Immersive fullscreen + teardown on tab destroy; `onShowCustomView`
  rejects when the view cannot be shown or the tab is destroyed (US2).
- **FR-003** No `evaluateJavascript` on a destroyed WebView from GM_xmlhttpRequest
  callbacks or delayed page-fit checks.
- **FR-004** Unique download ids; serialized `downloads.json` writes; failures logged (US3).
- **FR-005** Unreadable vault kept aside (`vault_unreadable_<ts>`) instead of overwritten (US4).
- **FR-006** Pending file-chooser callback answered when the activity is destroyed.
- **FR-007** CI analyze step: `flutter analyze --no-fatal-infos --no-fatal-warnings`
  without `|| true`; fix any errors reported.
- **FR-008** Logged instead of silent catches in touched code.

## Out of scope (reviewed, risky or not a defect — reported, not changed)
See plan.md "Not changed".

## Success Criteria
- CI build green with the strict analyze step; release APK signed with the permanent key.
