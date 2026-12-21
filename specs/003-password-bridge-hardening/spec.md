# Feature Specification: Password Bridge Hardening for 1.0.3+10

**Feature Branch**: `v1.0.3` (spec id `003-password-bridge-hardening`)
**Created**: 2026-12-21
**Status**: Implemented
**Input**: "The `__neonPw` JS bridge has no secret token and is reachable from every
frame; saved passwords autofill on page load without a tap. Only the top-level main
frame may use it; credentials only for the exact origin of the main frame; no autofill
on load (show a suggestion, fill after a tap); never expose passwords to iframes or
other origins; keep save prompts main-frame only. Keep the biometric gating for
show/copy and the vault format."

## User Scenarios & Testing

### User Story 1 - Frames and other origins cannot use the bridge (P1)
A cross-origin (or same-origin) iframe, an ad frame or a script in another frame
cannot trigger save prompts, fill suggestions or receive a password.
**Acceptance**: there is no `addJavascriptInterface` password object. The bridge is a
`WebViewCompat.addWebMessageListener` object whose callback drops every message with
`isMainFrame == false`, whose Chromium-reported `sourceOrigin` differs from the tab's
current page origin, or whose token differs from the per-page random token (rotated on
every `onPageStarted`, handed only to the main frame by `evaluateJavascript`).
WebViews without `WEB_MESSAGE_LISTENER` get no password bridge at all.

### User Story 2 - No autofill without a tap (P1)
Opening a login page never writes a saved password into it.
**Acceptance**: when the main frame shows a password field the app shows a
"Fill password" chip (usernames only reach Flutter). The password is injected only from
`pwFill`, i.e. after the user taps the chip (or picks an account when there are several).

### User Story 3 - Exact-origin matching (P1)
A login saved for `https://accounts.example.com` is never offered or filled on
`http://accounts.example.com`, `https://example.com`, `https://evil.example.com` or a
different port.
**Acceptance**: `Passwords.forUrl` / `save` compare `Passwords.exactOrigin`
(scheme://host[:non-default port]); `fill` re-checks that the main frame is still on the
origin the suggestion was made for, and the fill script checks `location.origin` and
`window.top === window` before writing.

### User Story 4 - Nothing else regresses (P2)
Save/update prompts still appear after a main-frame sign-in; show/copy in Saved
passwords still need fingerprint/face/screen lock; existing vaults still decrypt.

## Requirements
- FR-001 Password bridge reachable only from the main frame of the current origin.
- FR-002 Per-page random token on every bridge message.
- FR-003 No fill on load; fill only on user tap.
- FR-004 Exact-origin credential matching (no www/subdomain/scheme sharing).
- FR-005 Vault JSON format unchanged (`id,o,u,p,c,m`), same Keystore alias.
- FR-006 Version 1.0.3+10; `flutter analyze` passes in CI.

## Notes
- Logins saved before 1.0.3+10 under `https://www.example.com` are only offered on that
  exact origin now (previously shared with `example.com`).
