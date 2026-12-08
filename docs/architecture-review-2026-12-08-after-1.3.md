# Architecture review, after 1.3 (2026-12-08)

Second check-in today. The first one (`architecture-review-2026-12-08.md`) ran after 1.2, and its three chosen cards shipped in 1.3.

Survey:
- **File sizes:** the largest Swift file is still `Models.swift` (470 lines, one type: `AppModel`), then `CubbyBar/CubbyBar.swift` (228) and `CubbyKit/Rules.swift` (203). Nothing is near the 600-line signal. `AppModel` is over the 400-line type signal, by 70 lines.
- **Changed since 1.2:** `Showing.swift`, `Models.swift`, `SelfTest+Core.swift` (2 commits each), and the release tools (one commit). No Swift file changed for a bug.
- **Fix log:** still 5 entries, none new. The two "showing" entries now have one owner (`Showing`, 19 unit tests). The release entry now has one owner (`tools/check-app.sh`, run by `build.sh` and `release.sh`).
- **Structure:** CubbyKit (pure rules) ← Cubby (AppKit and SwiftUI) → MenuBarShim (Obj-C). There is one protocol, `VisibilityBackend`, with two adapters (Native and Fake). `AppEnvironment` holds AppModel's system calls, with a live and a sample adapter.
- **Friction list:**
  - No `private struct` is defined twice.
  - No pass-through wrappers.
  - No pure logic left inside `AppModel` that a unit test needs: hiding lists, sections, search, sync merging, profiles and showing all live in CubbyKit.
  - Test hooks are still in the app target (`clearForSnapshot`, `useSampleApps`). They are guarded by `Store.isOverridden`, as noted in the last review.

## AppModel's settings setters  [Speculative]

Files: Sources/Cubby/Models.swift (`setChevronOpensBar`, `setNewAppsGoTo`, `setHideAgainAfter`, `setShowAllOnCapture`, `setShowOnHover`, `setSyncWithICloud`, `updateState`)
Signal: AppModel is 470 lines, over the 400-line type signal.
Problem: there are six small setters, each one "set a field, save, maybe tell someone". Adding a setting means adding another one.
Why speculative: each setter is 3–5 lines and has its own side effect: the timer, the hover watcher, iCloud. A generic `set(\.keyPath, value)` would hide those side effects, and it would save about 20 lines. Deletion test: delete the setters and their side effects spread into the Settings views, so they earn their place.

## A CI job for every push  [Worth exploring, done 2026-12-08]

Files: .github/workflows/ (new), build.sh, tools/check-app.sh, tools/test-appcast.sh
Signal: release tooling is now testable without this Mac's keys (`swift test`, `tools/test-appcast.sh`, and `check-app.sh` on an ad hoc build), but nothing runs it on a pull request.
Problem: a contributor's pull request could break the unit tests or the feed format, and nobody would notice until the next `tools/release.sh`.
Proposal: one GitHub Actions job on a macOS runner that runs:
- `swift build`
- `swift test`
- `tools/test-appcast.sh`
- `./build.sh` without `Signing/`, which signs ad hoc and runs `check-app.sh`, skipping the Developer ID checks

It doesn't notarize or publish.
Benefits: pull requests get the same checks as a release, minus signing.
Runners (checked 2026-12-08): GitHub's `xcode-27` runner is generally available. It runs macOS 27.0.1 and ships Xcode 27.0, 27.1 (the default) and 27.2 (27B52), the same Xcode as this Mac. Cubby needs less than that anyway:
- The package targets the macOS 26 SDK with Swift tools 6.2.
- `MenuBarClientCore` is loaded with `dlopen` when the app runs, so building doesn't need it.

Without `Signing/` or a certificate, `build.sh` signs ad hoc, and `check-app.sh` skips the Developer ID checks. The self-test stays local because it needs Accessibility.
Proof: the job passes on master and fails on a branch that breaks the golden feed.
Plan: one commit for the workflow, plus a status badge in the README.

## Test hooks in the app target  [Speculative, unchanged]

Same as the last review: they're guarded by `APP_STORE` in /tmp, and moving them out would need a second app target.

## Top recommendation

**The code is fine.** No card is Strong. The areas that had repeat bugs (showing, and releases) were each given one owner in 1.3, and nothing has broken since. The next real signal will come from the next feature: before building it, ask what change would make it easy.

If you want one thing now, it's **the CI job**, once a runner with the macOS 27 SDK exists.

Considered, not recommended:
- **Splitting `AppModel`:** what's left is the hiding core plus thin setters. Splitting it would move code without making any of it testable that isn't already.
- **Moving `openApp` into its own type:** it's 28 lines that sequence the hider, the scanner and AX presses. Its rules (where an icon goes, the notch) are already in CubbyKit.
- **Rewriting `release.sh` in Swift:** after 1.3 it's 180 lines of steps that call `check-app.sh` and `appcast.swift`. The parts that hold logic have already moved out and have tests.

## Result (2026-12-08)
- **CI job** (`.github/workflows/ci.yml`, two commits): on `xcode-27` with Xcode 27.2, every push and pull request runs `swift test`, `tools/test-appcast.sh`, `./build.sh` (ad hoc signed) and `tools/check-app.sh`. The first run passed in about 2 minutes: macOS 27.0.1, 70 tests, the golden feed, and CHECK-APP PASS. The README has a CI badge.

## Re-check (2026-12-08, after the CI job)
Nothing in `Sources/`, `Tests/` or `Package.swift` changed since this review. The commits since then only added CI, documented it, and limited it to code changes. The fix log still has 5 entries, and all 3 CI runs passed. The verdict stands: **the code is fine**, with no Strong card. The next check-in belongs before the next feature, or after a new fix-log entry.
