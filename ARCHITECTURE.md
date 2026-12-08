# Cubby architecture

## Targets (dependencies point down)

- `Cubby` (app, main actor): AppKit entry point, chevron, Cubby bar, Settings, and system adapters.
  - `Settings/`: one file per Settings page (Apps, General, Shortcuts), the Relaunch Apps sheet, and the shortcut recorder. `SettingsView.swift` holds only the tabs.
  - `CubbyBar/`: the Cubby bar.
    - `CubbyBar.swift`: the controller (show, place, close, open an app, search keys).
    - `BarPanel.swift`: the panel and its key routing (`BarKey`, `BarSelection`).
    - `CubbyBarView.swift`: the SwiftUI strip.
  - `SelfTest/`: the in-app self-test (`--selftest`). `SelfTest.swift` is the runner and `check`; one extension file per milestone holds that milestone's checks.
  - `System/`: adapters for Accessibility, the private framework, Carbon hotkeys, login items, and spacing defaults.
- `CubbyKit` (pure Swift, unit-tested): rules (`AllowList`, `CubbyState`, `Inventory`, `DragSections`, `ChangeDetector`, `IconSpacing`, `Shortcut`, `Showing`) and `Hider`, which holds at most one list behind `VisibilityBackend`.
- `MenuBarShim` (Objective-C): the only code that touches macOS 27's private `MenuBarClientCore`; catches exceptions.

## The model

`AppModel` (Models.swift) owns the state that hiding depends on:
- the chevron mode
- rules and sections
- the apps inventory
- drag-to-section
- the Cubby bar's open-app flow
- Show When It Changes
- shortcuts

When hidden apps come and go is one pure rule, `Showing` in CubbyKit (unit-tested). Clicks, the shortcut, hover, the microphone and camera, launch, and Hide again after all send a `ShowEvent` to `AppModel.handle(_:)`, which carries out the returned plan: the mode, the timer, and whether to open the Cubby bar.

Features with their own timers live in their own files, each owned by `AppModel` with a weak reference back for the few calls they make:
- `ChangeWatch`: Show When It Changes.
- `HoverReveal`: Show when hovering.
- `ICloudSync`: Sync sections with iCloud.

Settings that never touch hiding live in their own small models (`SpacingSettings`, `LoginSettings`). Profiles are an `AppModel` extension in `AppModel+Profiles.swift`. Like every file outside `Models.swift`, it writes state through `updateState`, which always saves. Everything is saved in one JSON file (`Store.url`). Every field decodes as optional, so older files keep loading.

## Seams (production adapter / test adapter)

| Seam | Production | Test |
| --- | --- | --- |
| `VisibilityBackend` | `NativeVisibility` (shim) | `FakeVisibility` |
| `AppModel.env` (`AppEnvironment`): `scan`, `running`, `isMenuBarBusy`, `iconPositions`, `pressIcon`, `registerShortcut`, `now` | `AppEnvironment.live`: `MenuBarScanner` (AX), NSWorkspace, `MenuBarActivity`, `HotKeys` (Carbon), the clock | the self-test sets single fields on `model.env` (sample apps from `SeedData`, fake presses, a fixed clock) |
| `ChangeWatch.texts` | `MenuBarScanner` | closure in `SelfTest` |
| `ICloudSync.read`, `write`, `signedIn` | NSUbiquitousKeyValueStore | an in-memory store in `SelfTest` |
| `SpacingSettings.write`, `relaunch` | `SpacingDefaults`, `AppRelauncher` | closures |
| `LoginSettings.setItem` | `LoginItem` (SMAppService) | closure |

Test and snapshot runs set `APP_STORE`. With it set, Cubby never touches the real menu bar, the login items, or the icon spacing.

## Threading

- The UI and the model run on the main actor (default isolation).
- Accessibility reads and presses run in detached tasks with a 0.25 s messaging timeout.
- The private framework calls back on the main queue.
