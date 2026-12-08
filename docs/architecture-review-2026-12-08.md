# Architecture review, after 1.2 (2026-12-08)

Survey:
- **File sizes:** no Swift file is near 600 lines. The largest are `Models.swift` (460, one type: `AppModel`), `CubbyBar/CubbyBar.swift` (228), and `CubbyKit/Rules.swift` (203). Release tooling is `tools/release.sh` (211 lines of zsh) and `build.sh`.
- **Changed in the last 10 days:** the releases drove it: `Models.swift` 6 commits, `Info.plist.in` 5, `release.sh` 4, `App.swift` 4, `build.sh` 3.
- **Fix log, 5 entries:**
  1. Hover apps never hid, plus 3–4% CPU (2026-11-28).
  2. Accessibility after a signing change (2026-11-28).
  3. Flaky bar self-test checks (2026-11-28).
  4. Shown apps stuck showing, plus Settings behind other windows (2026-11-29).
  5. 1.1 shipped without updater settings (2026-11-30).

  Entries 1 and 4 are the **same area**: getting into and out of "showing".
- **Structure:** unchanged since the last review, plus `AppEnvironment` (one seam for AppModel's system dependencies) and Sparkle (`Updater`). No duplicated private types, and every seam has a production and a test adapter.

## When apps leave the menu bar again, as one pure rule  [Strong, done 2026-12-08]

Files: Sources/Cubby/Models.swift (`toggle`, `setMode`, `scheduleHideAgain`, `captureStarted`, `captureEnded`, `resumeHideAgain`, `shownByCapture`), Sources/Cubby/HoverReveal.swift (`shownByHover`), Sources/Cubby/Chevron.swift (`clicked`: bar or hide), Sources/Cubby/App.swift (launch)
Signal:
- Two fix-log entries in the same area: hover-shown apps never hid, and apps stuck showing with no way back in bar mode.
- Pure logic sits inside `@MainActor` types, so unit tests can't reach it.

Problem:
- Six events can show apps:
  - a click
  - Option-click
  - the shortcut
  - hover
  - the microphone or camera
  - launching in the "showing" state
- Each event decides on its own, in three files, whether "Hide again after" starts and what the next click does. `shownByHover` lives in HoverReveal, and `shownByCapture` and `resumeHideAgain` live in AppModel.
- Example: the 2026-11-29 bug was one missing path. A launch in "showing", or the end of a capture, never started the timer. In bar mode, a click opened the bar instead of hiding.
- A new way to show apps (a Focus, a URL) would have to get every rule right again.

Proposal: one value type in CubbyKit that takes an event and returns what to do, tested exhaustively:
```swift
public enum ShowReason: Sendable { case click, optionClick, shortcut, hover, capture, launch }
public enum ShowEvent: Sendable { case show(ShowReason), chevronClick(opensBar: Bool), pointerLeft, captureEnded, hideAgainFired(busy: Bool) }
public struct ShowingPlan: Equatable, Sendable { public var mode: BarMode; public var startHideAgain: Bool; public var openBar: Bool }
public struct Showing: Sendable {
    public private(set) var mode: BarMode
    public private(set) var reason: ShowReason?
    public mutating func handle(_ event: ShowEvent, hideAgainAfter: Int) -> ShowingPlan
}
```
AppModel keeps one `Showing`, calls `handle`, and carries out the plan: `setMode`, start or stop the timer, open the bar. HoverReveal and the capture monitor send events instead of keeping flags. The chevron asks the plan whether to open the bar.

Benefits:
- **Locality:** every "showing" rule sits in one file.
- **Leverage:** a new way to show apps is one `ShowReason` case.
- **Tests:** every event against every state becomes a unit test in CubbyKit (about 30 cases, run in milliseconds) instead of timed self-test checks. Rules that become unit tests include "a capture ending hides only what capture showed" and "a click while showing hides, in bar mode too".

Proof of same behavior:
- The 106 self-test checks pass. These include S-006, S-012, S-013, S-034 and the 2026-11-29 checks.
- The 51 unit tests pass, plus the new transition tests.
- A manual pass of hover, click, Option-click and the mic on this Mac.

Plan:
1. Add `Showing` with its tests in CubbyKit (no callers yet).
2. Move AppModel's `toggle`, capture, and launch paths onto it.
3. Move HoverReveal and the chevron's click onto it, then delete `shownByHover` and `shownByCapture`.

## CLAUDE.md describes the template, not Cubby  [Strong, small, done 2026-12-08]

Files: CLAUDE.md
Signal: the instructions agents read first are wrong in four places:
- They say "SwiftData database", but Cubby stores one JSON file.
- They say "App.swift has the window… and the database location", but Cubby has no main window and the store is in `Models.swift`.
- They mention "every sidebar page", but there are no sidebar pages.
- They say "Never test against the real database", but the real file is `Cubby.json`.

Problem: an agent following CLAUDE.md looks for SwiftData models and a sidebar that don't exist.
Proposal: rewrite the Layout and Build sections to match ARCHITECTURE.md:
- a menu bar app
- the JSON store (`Store.url`)
- Settings tabs and the Cubby bar as the snapshot pages
- the real folders (`CubbyBar/`, `Settings/`, `System/`, `SelfTest/`)

Proof: nothing to run. Every path and name it mentions exists (grep).
Plan: one commit.

## One release checker for build, release, and CI  [Worth exploring, done 2026-12-08]

Files: tools/release.sh (211 lines), build.sh
Signal:
- Release tooling changed 4 times in 10 days.
- One fix-log entry: 1.1 shipped without its updater, and only a later guard catches that now.
- The script mixes zsh, inline Python (notes to HTML) and heredoc XML, and is tested only by `--dry-run`.

Proposal: `tools/check-app.sh <app>`, which checks a built app:
- version and build
- SUFeedURL and SUPublicEDKey
- Sparkle.framework and its signatures
- entitlements
- staple and Gatekeeper, when notarized

`build.sh`, `release.sh` (before and after publishing), and a future CI job all call it. The notes-to-HTML conversion and the appcast writing move to a small Swift script, with a golden-file test against the 1.2 appcast.
Benefits: the build and the release use the same checks, and the feed format gets a test.
Proof: running it on the released 1.2 zip passes, and running it on the 1.1 zip fails on the missing SUFeedURL.

## Test hooks in the app target  [Speculative]

Files: Sources/Cubby/SelfTest/, Snapshot.swift, SeedData.swift, `AppModel.clearForSnapshot`, `useSampleApps`
Signal: test-only code ships in the app, which is a friction item in this skill's list.
Why speculative: it's the template's design (the self-test drives the real app), every hook refuses to run without `APP_STORE` in /tmp, and moving it out would mean a second app target. Revisit only if a hook ever runs in a user's app.

## Top recommendation

1. **CLAUDE.md** first: small, and it affects every future session.
2. **"When apps leave the menu bar again"**: the only area with repeat bugs, and it turns timing-dependent rules into fast unit tests.

Considered, not recommended:
- **Splitting `AppModel` further** (460 lines). What's left is the hiding core: mode, rules, the allow-list, opening apps. The "showing" card takes out about 40 more lines. Splitting the rest would only move code around.
- **A protocol for Sparkle's updater:** `Updater` is already a thin, optional wrapper, and Sparkle has its own test UI.
- **Moving the release step to GitHub Actions:** notarizing needs the Developer ID key and the notary profile on this Mac. It's possible later, with secrets.

## Result (2026-12-08)
- **CLAUDE.md** (one commit): it describes the menu bar app, the JSON store, the real folders and snapshot pages, the private-framework shim, and where the hiding research is.
- **Showing** (three commits):
  1. `Showing` with 19 unit tests.
  2. AppModel's paths and the hotkey moved onto it.
  3. Hover and the chevron click moved onto it.

  `shownByHover` and `shownByCapture` are gone.
- **Proof:**
  - The self-test output was identical to the baseline after every step: 106 checks, three runs after the last step.
  - 70 unit tests pass.
  - A manual pass on this Mac covered the bar, hover, click-to-hide and Option-click.
- **One deliberate change:** if the user Option-clicks to show everything during a call, the call ending no longer hides their apps. Before, it did, which went against "a capture ending hides only what capture showed".
- **One release checker** (one commit):
  - `tools/check-app.sh <app> [--version X] [--notarized]` checks the bundle id, version and 12-digit build, minimum macOS, LSUIElement, SUFeedURL and SUPublicEDKey against `Info.plist.in`, Sparkle.framework and its rpath, the Focus Filter metadata, the icon, the deep strict signature, and for Developer ID builds the hardened runtime, timestamp, profile and iCloud entitlement. `--notarized` adds the stapled ticket and Gatekeeper.
  - `build.sh` runs it after every build (and with `--notarized` after `--notarize`) and fails the build on any FAIL. `release.sh` runs it on the build and again on the zip downloaded from the published release, before touching the Homebrew tap.
  - `tools/appcast.swift` replaces the awk notes, the inline Python and the heredoc XML. `tools/test-appcast.sh` rebuilds the published 1.2 feed byte for byte from `tools/golden/appcast-1.2.xml`.
  - Proof: the released 1.2 app passes (with `--notarized`); the released 1.1 app fails on SUFeedURL and SUPublicEDKey; a build with SUFeedURL removed from `Info.plist.in` stops `build.sh`; the `notes` output matches the published 1.0.1, 1.1.1 and 1.2 release notes; a `release.sh --dry-run` passes.
  - Not done: the CI job. Notarizing needs this Mac's keys, and hosted runners may not have the macOS 27 SDK yet; when one exists it runs `build.sh`, `swift test` and `tools/test-appcast.sh`.
