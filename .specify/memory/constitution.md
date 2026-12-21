<!--
Sync Impact Report
- Version: (template) → 1.0.0 (initial ratification)
- Principles added: I–VII (all new)
- Sections added: Release & Branch Policy, Development Workflow & Quality Gates, Governance
- Templates: plan-template.md "Constitution Check" gates map to principles I–VII (no edit needed);
  spec/tasks templates unchanged.
- Follow-up TODOs: none
-->

# NeonBrowser Constitution

NeonBrowser is a private Android browser: Flutter UI + Kotlin native core on the
Android System WebView (Chromium).

## Core Principles

### I. Permanent Release Signing (NON-NEGOTIABLE)
Every release APK MUST be signed with the project's permanent release keystore,
supplied to CI only through repository secrets. A build MUST fail rather than fall
back to the debug key. The v2 signing certificate of every delivered APK MUST be
verified against the known fingerprint before it is handed out. Keys, passwords,
tokens and other secrets MUST NEVER appear in the repository, in specs, in logs or
in CI output.

### II. CI-Only Builds
APKs are built only on GitHub Actions, never on a developer or agent machine.
Temporary diagnostic workflows (e.g. emulator probes) are allowed on a release
branch and MUST be removed before the final commit of that release.

### III. Protected Branches & Releases
Work happens on the release branch (e.g. `v1.0.3`). Nothing is pushed to `main`,
and no tags, GitHub releases or announcements (Telegram etc.) are made without the
owner's explicit approval.

### IV. Privacy First
No analytics, no telemetry SDKs, no crash reporters. Tracker blocking, HTTPS-only,
third-party-cookie blocking and the password vault stay on by default. A privacy
feature may be relaxed only for a narrowly scoped, documented compatibility reason
(e.g. YouTube compatibility mode), and only where it is needed.

### V. No Silent Failure
Exceptions MUST NOT be swallowed silently. A caught exception either changes
behaviour visibly (fallback, error event, user message) or is logged (`Log.w` with a
tag, never with secrets or page content). "// ignore" without a reason is a defect.

### VI. Analyze Must Pass
`flutter analyze` MUST report zero errors; the CI step fails on errors (warnings
and infos are reported, not fatal). Kotlin must compile without new warnings in
touched code.

### VII. Minimal, Root-Caused Changes
Fixes target a diagnosed root cause with evidence; when the cause cannot be proven,
the spec says so and the change is the smallest robust one. Behaviour for
unaffected sites and features stays unchanged.

## Release & Branch Policy
- Version in `pubspec.yaml` is bumped (`x.y.z+build`) for every delivered build.
- Delivered artefacts record: CI run id, commit, APK size and signing-cert prefix.

## Development Workflow & Quality Gates
- Spec-driven: `specs/<nnn-feature>/spec.md → plan.md → tasks.md`; implementation
  follows `tasks.md` and checks items off.
- Gates before delivery: CI build green (analyze + release build), signature check,
  temporary workflows removed, anything unverified listed in the report.

## Governance
This constitution supersedes ad-hoc practice. Amendments are made by editing this
file with a version bump (semantic: MAJOR for removed/redefined principles, MINOR
for new principles/sections, PATCH for wording) and a Sync Impact Report.

**Version**: 1.0.0 | **Ratified**: 2026-12-21 | **Last Amended**: 2026-12-21
