import AppKit
import CubbyKit

/// Everything AppModel needs from the system, in one place. `.live` talks to
/// macOS; the self-test changes single fields on `model.env` to drive the
/// model with sample apps and fake presses. Feature types keep their own seams
/// (ChangeWatch, SpacingSettings, LoginSettings, ICloudSync).
struct AppEnvironment {
    /// The menu bar icons of every running app (Accessibility).
    var scan: () async -> [MenuBarIcon]
    /// The bundle ids of every running app.
    var running: () -> Set<String>
    /// Whether the pointer is in the menu bar or one of its menus is open.
    var isMenuBarBusy: () -> Bool
    /// The label and left edge of each of an app's icons.
    var iconPositions: (String) async -> [(label: String, x: Double)]
    /// Presses one of an app's icons: bundle, icon index, its stale x, whether to wait for it to move.
    var pressIcon: (String, Int, Double?, Bool) async -> IconPress
    /// Registers a global shortcut; false when macOS refuses it.
    var registerShortcut: (Shortcut?, HotKeys.Action) -> Bool
    /// The time, for change stamps and Show When It Changes.
    var now: () -> Date

    static let live = AppEnvironment(
        scan: { await MenuBarScanner.scan() },
        running: { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) },
        isMenuBarBusy: { MenuBarActivity.isBusy() },
        iconPositions: { await MenuBarScanner.icons(ofBundle: $0) },
        pressIcon: { await MenuBarScanner.press(bundle: $0, index: $1, staleX: $2, waitForMove: $3) },
        registerShortcut: { HotKeys.shared.set($0, for: $1) },
        now: { .now }
    )
}
