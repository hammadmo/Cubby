# Architecture review, end of M5 (2026-11-27)

Survey:
- Largest files: `Models.swift` 451 lines, `SelfTest.swift` 398, `SettingsView.swift` 309, `CubbyBar.swift` 275.
- Most-changed files in 30 days: `Models.swift` 11 commits, `SettingsView.swift` 10, `SelfTest.swift` 10.
- Targets: `CubbyKit` (pure rules, 31 unit tests), `MenuBarShim` (Obj-C private API), `Cubby` (app).
- Seams with two adapters: `VisibilityBackend` (Native, Fake), plus closures on `AppModel` for scan, running apps, press, shortcuts, login items, and spacing.

## Settings-only features out of AppModel  [Strong]

Files: Sources/Cubby/Models.swift (451 lines)
Signal: a type over 400 lines, touched by 11 of the last commits. Seven concerns live in one class: chevron mode, apps and sections, the Cubby bar, Show When It Changes, icon spacing, open at login, and shortcuts.
Problem: icon spacing and open at login never touch hiding, yet every change to them edits the hiding model and its observation surface. Example: S-025 added six members to `AppModel` to drive one picker and one sheet.
Proposal: move each into its own small `@Observable` type in its own file, owned by `AppModel`:
```swift
@Observable final class SpacingSettings {      // Icon spacing + Relaunch Apps sheet
    var current: IconSpacing; var relaunchOffer: [MenuBarApp]?
    var write: (IconSpacing) -> Void; var relaunch: ([String]) async -> Void
    func set(_ spacing: IconSpacing, apps: [MenuBarApp]); func relaunchOffered() async
}
@Observable final class LoginSettings {        // Open at login
    var state: LoginItem.State; var error: String?; var setItem: (Bool) -> LoginItem.State?
    func set(_ on: Bool)
}
```
`AppModel` keeps `let spacing: SpacingSettings` and `let login: LoginSettings`; views read `model.spacing.current`.
Benefits: locality (spacing and login changes stay in their own files), `AppModel` drops to about 400 lines, and each type can be tested without the hider.
Proof of same behavior: all 71 self-test checks and 31 unit tests pass unchanged in meaning, and the General and relaunch-sheet snapshots are identical.
Plan: (1) add both types, move the logic, switch callers. One commit.

## Settings pages in their own files  [Worth exploring, done 2026-11-27]

Files: Sources/Cubby/SettingsView.swift (309 lines)
Signal: changed in 10 commits; it holds four pages and a sheet.
Proposal: `Settings/AppsSettings.swift`, `Settings/GeneralSettings.swift`, `Settings/ShortcutSettings.swift`, and `Settings/RelaunchSheet.swift`, with `SettingsView` keeping only the tab enum.
Benefits: smaller diffs per story. No behavior change.

## Self-test split by milestone  [Speculative]

Files: Sources/Cubby/SelfTest.swift (398 lines)
Already grouped into `run`, `runBar`, `runKeyboard`, `runSystem`, `runChanges`, and `runSpacing`. A split into files would help only once it passes about 600 lines.

## Top recommendation

Move icon spacing and open at login out of `AppModel` (Strong). Shortcuts stay in `AppModel` for now, because they save into `CubbyState`, and moving them would need a store seam this check-in doesn't justify.

Considered, not recommended:
- A protocol for the AX scanner: closures already make it swappable, and a protocol with one real adapter would be shallow.
- Moving `openApp` into CubbyKit: its logic is mostly awaiting OS effects. The list decisions are already in `AllowList.adding`.
