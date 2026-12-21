# Feature Specification: YouTube Playback Compatibility Mode

**Feature Branch**: `v1.0.3` (spec id `001-youtube-playback-compat`)
**Created**: 2026-12-21
**Status**: Implemented (pending device confirmation)
**Input**: "On the user's phone, m.youtube.com watch pages load but the player shows
'Video unavailable' with default settings, with or without the youtube-adb userscript.
The 1.0.3+8 fix (stock WebView UA on YouTube) did not help."

## User Scenarios & Testing

### User Story 1 - Watch a YouTube video (Priority: P1)
A user opens a YouTube watch page (from the home shortcut, a link or the address bar)
with default settings and the video plays like in a stock browser.

**Independent Test**: Install the build, keep default settings, open
`https://m.youtube.com/watch?v=jNQXAC9IVRw`, tap play.

**Acceptance Scenarios**:
1. **Given** default settings (tracker blocker, Speed mode, HTTPS-only on, 3P cookies
   blocked), **When** a watch page is opened, **Then** no request of the page is
   blocked or rewritten by the app and the player does not show "Video unavailable"
   because of the app.
2. **Given** a tab on YouTube, **When** the user navigates to another site, **Then**
   all privacy features apply again to that site.

### User Story 2 - Embedded YouTube players (Priority: P2)
YouTube iframes on other sites (`youtube.com/embed`, `youtube-nocookie.com/embed`)
are not broken by the tracker blocker.

**Acceptance**: requests whose Referer is a YouTube page, or that go to YouTube
hosts, are not intercepted.

### Edge Cases
- Back/forward and restored tabs onto YouTube (no `shouldOverrideUrlLoading`).
- Desktop-site mode on YouTube: desktop UA kept, other compat rules still apply.
- Private tabs: same rules, private cookie profile.
- Neon Extensions the user enabled (e.g. youtube-adb) still run; if YouTube refuses
  ad-blocked clients, that is the user's own choice.

## Requirements

### Functional Requirements
- **FR-001**: Compatibility mode MUST be active while the tab's main frame is on
  youtube.com, youtu.be, youtube-nocookie.com or youtubekids.com (any subdomain).
- **FR-002**: In compat mode `shouldInterceptRequest` MUST return `null` for every
  request (no tracker blocking, no Speed-mode skipping, no DoH re-fetching).
  The same applies to any request to YouTube media/API hosts (googlevideo.com,
  ytimg.com, ggpht.com, youtubei/youtube.googleapis.com) and to requests whose
  Referer is a YouTube page (embedded players).
- **FR-003**: Third-party cookies MUST be accepted for the tab while in compat mode
  and revert to the user's setting when leaving it.
- **FR-004**: The tab MUST use WebView's stock user agent in compat mode (unless
  Desktop site is on), so UA and client hints match.
- **FR-005**: The app MUST NOT inject its own scripts on compat pages (password
  watcher, page-fit probe, anti-fingerprint); enabled Neon Extensions still run.
- **FR-006**: HTTPS-only upgrading and Speed-mode prefetching MUST skip compat sites.
- **FR-007**: Every other site MUST behave exactly as in 1.0.3+8.

### Key Entities
- **SiteCompat**: host classification (page sites, media hosts, embedded frames).

## Success Criteria
- **SC-001**: On the CI emulator, a YouTube page shows zero app-blocked requests
  (no `googleads.g.doubleclick.net/pagead/id` CORS failure) and no app scripts.
- **SC-002**: On the user's device the video plays (cannot be verified in CI: the
  emulator's egress gets YouTube's "Sign in to confirm you're not a bot" wall, also
  in stock Chrome).

## Assumptions / Root-cause evidence
- Evidence (CI emulator, 1.0.3+8, runs ytdbg3/ytdbg5): on m.youtube.com the app's
  tracker blocker answered `googleads.g.doubleclick.net/pagead/id` with an empty
  `text/plain` 200 response (page sees a CORS `MissingAllowOriginHeader` failure),
  i.e. YouTube's ad-block detection signal fires; `doubleclick.net`,
  `googleadservices.com`, `imasdk.googleapis.com`, `pagead2.googlesyndication.com`
  are on the blocklist. The player response itself could only be observed as
  `LOGIN_REQUIRED` (bot wall) on the emulator for every UA/hint variant, so the
  exact reason on the device could not be read.
- Most likely root cause: YouTube refuses playback to clients whose ad requests are
  blocked ("Video unavailable"/"content isn't available"), combined with the UA /
  client-hint mismatch fixed in +8. This is consistent with "with or without
  youtube-adb" (both block ads). Not proven on the device.
