# Feature Specification: Page Translation and Nine More Neon Extensions (1.0.4+11)

**Feature Branch**: `feature/translate` (spec id `004-page-translation`, from `902cb71`)
**Created**: 2026-12-22
**Status**: Implemented
**Input**: "Online page translation from the ⋯ menu («ترجمهٔ صفحه»): in-place text
translation through Google Translate's free endpoint called from the native side,
Show original, MutationObserver for dynamic content, RTL for Persian; an auto-suggest
chip when the page language differs from the target (Translate / Never this language /
Never this site / Always translate); Settings › Translation (target = UI language by
default, offer on/off, reset lists); disabled on YouTube compatibility domains,
file:// and internal pages; no auto-offer in incognito; EN+FA strings. Add nine
userscripts to Neon Extensions like the existing ten (off by default, downloaded only
when enabled, EN+FA descriptions); extend the GM shim safely as needed; script
downloads go through the app's download manager. Leave out the M3U8 Video Detector."

## User Scenarios & Testing

### User Story 1 - Translate a page on demand (P1)
⋯ › Translate page translates the visible text of the main frame in place into the
target language; the same item then reads "Show original" and restores every string.
**Acceptance**: text nodes and `placeholder`/`title`/`alt`/`aria-label` attributes are
translated; `script/style/code/pre/textarea/select/svg/math`, contenteditable,
`translate="no"` and `.notranslate` content and form values are left alone. Network
requests go only from Kotlin (`Translator.kt`) to `translate.googleapis.com`, without
cookies or referrer; the page-side object has a random per-tab name and no bridge.
Restore puts back the exact original DOM text (jsdom check: identical outerHTML).

### User Story 2 - Dynamic content (P1)
Text added or changed after translation (feeds, SPA navigation) is translated too.
**Acceptance**: a MutationObserver queues new/changed text; Kotlin polls the queue
every 1.5 s while translated; at most 400 000 characters per page are sent.

### User Story 3 - Offer chip (P2)
After a page loads, its language (html `lang` checked against the script of its text,
otherwise a 300-character sample sent to Google's detector) is compared with the target;
when it differs, a chip offers Translate, and in its menu Always translate *lang*,
Never translate *lang*, Never translate this site.
**Acceptance**: no offer on private tabs, YouTube compat pages, non-http(s) pages, sites
on the never list (checked before any sample is sent), pages with fewer than 40
letters, languages on the never list; "always" languages translate without a chip
(not on private tabs).

### User Story 4 - Settings › Translation (P2)
Target language (default "App language"), Offer to translate on/off, the three lists
(tap an entry to remove it) and Reset translation choices, with a privacy note.

### User Story 5 - RTL (P2)
Translating into fa/ar/he/ur/… sets `dir="auto"` on non-flex/grid parents of translated
text and `lang` on `<html>`; both are undone by Show original.

### User Story 6 - Nine more Neon Extensions (P1)
Picviewer CE+ (24204), AdsBypasser (4881), YouTube Tools All in one (460680),
DownloadAllContent (25068), Twitter Media Downloader (423001), SearchJumper (445274),
Auto Close YouTube Ads (9165), YouTube Subtitle Downloader (5368), Download Original
Picture (396746): 19 catalog entries in total, off by default, EN+FA descriptions.
**Acceptance**: `@resource` files are downloaded with the script (≤1 MB each, ≤3 MB
total; install fails if one fails) and served by `GM_getResourceText/URL`;
`GM_getValues/GM_setValues/GM_deleteValues` (and `GM.*`) exist; scripts that only
`@match` twitter.com also run on x.com; `GM_download` and blob/data saves go through
the app's download manager (`Downloads.start` / `saveBytes`).

## Out of scope
M3U8 Video Detector (608269) — left out on request. Offline translation, translating
iframes, translating the page title in the tab strip separately.
