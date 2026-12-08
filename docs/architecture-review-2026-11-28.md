# Architecture review, end of M7 (2026-11-28)

Survey:
- Largest files: `SelfTest.swift` 572 lines, `Models.swift` 517 (one type, `AppModel`), `CubbyBar.swift` 359, `Rules.swift` 203.
- Most-changed files in the last two days: `Models.swift` 20 commits, `SelfTest.swift` 18, Settings files 14, `Rules.swift` 12, `App.swift` 11.
- Since the M5 review, M7 added these to `AppModel`:
  - Show when hovering: 36 lines, with its own task and state
  - the Cubby bar's open-app flow
  - search candidates
  - shortcuts
  - iCloud save hooks
  Profiles went to their own file (`AppModel+Profiles.swift`) through `updateState`.
- `AppModel` has 11 injectable closures. They are real seams, each with a production and a test adapter, but they're scattered across the type.
- `docs/FIXLOG.md` has 2 entries in different areas (hover, signing), so there is no repeating bug pattern.
- The ARCHITECTURE.md targets still hold: CubbyKit is pure and tested (51 unit tests), MenuBarShim is the only private-API code, and the app is main-actor.

## Timed features out of AppModel: Show When It Changes and Show when hovering  [Strong, done 2026-11-28]

Files: Sources/Cubby/Models.swift (517 lines; the two sections are 57 and 36 lines plus 9 stored properties)
Signal: a type over 400 lines, again; the most-changed file (20 commits). Both features own a background task, timing knobs, and private state that nothing else in `AppModel` reads.
Problem: the hover bug fix (FIXLOG 2026-11-28) and the CPU fix both edited `Models.swift`, though neither touched hiding logic. `hoverDelay`, `watchEvery`, `revealFor`, `iconTexts`, `detector`, `watchTask`, `hoverTask`, `pointerInZone`, and `shownByHover` all sit beside the core state.
Proposal: two small types in their own files, owned by `AppModel` like `SpacingSettings`, with a weak back-reference for the two calls they make (`setMode`, `apply`):
```swift
@MainActor final class HoverReveal {          // Show when hovering
    var delay: Duration
    func pointer(inZone: Bool)                 // the only entry point
}
@MainActor final class ChangeWatch {           // Show When It Changes
    var every: Duration; var revealFor: Duration
    var texts: (String) async -> [String]; var now: () -> Date
    func restart()                             // start or stop the loop for the current rules and mode
    func check() async                         // one pass (the self-test calls it)
    private(set) var revealing: String?
}
```
`AppModel` keeps `let hover: HoverReveal` and `let changes: ChangeWatch`, and calls `changes.restart()` where it calls `watchForChanges()` today. Callers change from `model.pointer(inZone:)` to `model.hover.pointer(inZone:)`.
Benefits: locality, since each timed feature lives in one file with its knobs. `AppModel` drops to about 420 lines. The self-test's hover and change checks set knobs on the feature they test.
Proof of same behavior: the 103 self-test checks (S-024 and S-034 included), 51 unit tests, the General and Showing snapshots, and an idle CPU sample with hover on (0.1%, from the M7 measurement).
Plan: (1) move Show When It Changes into `ChangeWatch`, switch callers, run the proof, commit; (2) the same for `HoverReveal`.

## The self-test in one file per milestone  [Worth exploring, done 2026-11-28]

Files: Sources/Cubby/SelfTest.swift (572 lines)
Signal: close to the 600-line mark; 18 commits; every new story appends to it.
Proposal: `SelfTest/SelfTest.swift` (runner, `check`, `finish`) plus `SelfTest+Core.swift` (M1–M2), `+Bar.swift` (M3–M4, S-030, S-031), `+System.swift` (M5), and `+M7.swift` as `extension SelfTest`. `check` becomes file-internal.
Benefits: one story's checks get added in one small file. No behavior change: the same 103 lines of output in the same order.

## The Cubby bar's view in its own file  [Worth exploring, done 2026-11-28]

Files: Sources/Cubby/CubbyBar.swift (359 lines: the controller, `BarPanel`, `BarSelection`, `BarKey`, `CubbyBarView`, and `BarIcon`)
Signal: three layers in one file (AppKit panel, key routing, SwiftUI view). Search touched all three.
Proposal: `CubbyBar/CubbyBar.swift` (controller and placement), `CubbyBar/BarPanel.swift` (`BarPanel`, `BarKey`, `BarSelection`), `CubbyBar/CubbyBarView.swift` (`CubbyBarView`, `BarIcon`).
Benefits: view changes stop touching the panel's key code. Snapshots `cubby-bar-*` prove it.

## The model's dependencies in one struct  [Speculative, done 2026-12-08]

Files: Sources/Cubby/Models.swift (11 injectable closures)
Signal: test hooks spread through the app target. They work, but a new seam means another scattered `@ObservationIgnored var`.
Proposal: `struct AppEnvironment { scan, running, pressIcon, iconPositions, registerShortcut, isMenuBarBusy, now, … }` with `.live`, passed to `AppModel.init`; the self-test builds a `.test` one.
Why speculative: it moves the same 11 seams into one place, and each is already a real seam with two adapters. Worth doing only if more seams arrive.

## Top recommendation

Move Show When It Changes and Show when hovering out of `AppModel` (Strong), in two commits. Then split the self-test before it passes 600 lines; the next story will push it over.

Considered, not recommended:
- Making `updateState` private again by moving profiles back into `Models.swift`. That would undo the locality the extension gave. `updateState` stays the single way other files write state, and it always saves.
- A protocol for `ICloudSync`'s store: its closures already make it testable, and it has one real store.
- Splitting `Rules.swift` (203 lines): it holds small related value types and is fine as is.

## Result (2026-11-28)
- The top card is done in two commits: `ChangeWatch.swift` and `HoverReveal.swift`. `Models.swift` went from 517 to 453 lines.
- Proof:
  - Three self-test runs after the change: 103/103, with the same checks as the baseline.
  - 51 unit tests pass.
  - The General, Showing, and Apps snapshots are the same size.
  - Idle CPU with hover on is still 0.1%.
- Found while proving it: the Cubby bar's keyboard checks (S-018, S-022, S-030) fail now and then, **before and after** the change. The old code failed in two of three runs. They are pre-existing and timing-related, most likely the `refresh()` that `CubbyBar.show()` starts in the background racing the test's own changes to `scan` and `running`. Not fixed here.
- S-024 failed once after step 1. Its sampling window was too tight: a 20 ms sample inside a 50 ms reveal. It now samples at 120 ms inside a 300 ms reveal.

## Next candidate (new)
### Make the Cubby bar self-test deterministic  [Strong, done 2026-11-28]
Signal: the same kind of failure (bar keyboard checks) in two of three runs of unchanged code.
Proposal: let the self-test wait for the bar's background refresh. Either `CubbyBar.show()` returns the refresh task, or the test awaits `model.refresh()` itself after `show()` with the bar's refresh turned off.
Proof: ten self-test runs in a row, all 103/103.
Result: the cause was input from the person at the Mac, not only the refresh race. The test bar took key focus and watched global clicks. Fixed with `CubbyBar.takesFocus` (off in test runs), and the self-test now awaits `show()`'s refresh. Ten runs: 103/103 each, with typing and clicking during the runs. See docs/FIXLOG.md.

Self-test split (2026-11-28): `Sources/Cubby/SelfTest/` now holds `SelfTest.swift` (runner, `check`, `finish`, 67 lines) and `SelfTest+Core` (163), `+Bar` (172), `+System` (73), and `+M7` (115). The output is identical to the baseline: the same 103 lines, in the same order.

Cubby bar split (2026-11-28): `Sources/Cubby/CubbyBar/` now holds `CubbyBar.swift` (controller, 228 lines), `BarPanel.swift` (panel and key routing, 51), and `CubbyBarView.swift` (the strip and its icons, 98).
- The self-test output is identical (103 checks, same order).
- All 8 bar snapshots are the same size.
- 51 unit tests and the grid lint pass.

One remaining card: the model's dependencies in one struct (Speculative).

Model dependencies (2026-12-08): `AppEnvironment.swift` holds AppModel's seven system dependencies (`scan`, `running`, `isMenuBarBusy`, `iconPositions`, `pressIcon`, `registerShortcut`, `now`), with a `.live` adapter. AppModel takes it in `init(env:)` and reads `env.…`. The self-test sets fields on `model.env`. The callbacks (`onChange`, `onSaved`, `onHoverSettingChange`) stay on AppModel, since they're outputs rather than dependencies. Feature types keep their own seams. Proof: the self-test output is identical (106 checks, same order), and 51 unit tests pass. Every card in this review is now done.
