import AppKit
import CubbyKit
import SwiftUI

// Cubby: a menu bar app (LSUIElement). Its only windows are Settings and Allow Accessibility.
//   Cubby                      the app
//   APP_STORE=<file> Cubby     use another rules file (tests, experiments); never touches the real menu bar
//   APP_SNAPSHOT=<dir> Cubby   save PNGs of every Settings tab and window in light and dark mode, then quit
//   APP_SEED=1 Cubby           use sample apps instead of the real menu bar (tools/snap.sh)
//   Cubby --selftest           run the self-test and quit with 0 or 1 (tools/selftest.sh)
//   CUBBY_REAL_ENGINE=1        with --selftest, also hold and release a real allow-list
//   Cubby --icloud-probe       check that this build may use iCloud key-value storage, then quit
//   APP_ACCENT=<id> Cubby      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Cubby           draw the grid and the layout probes over each window

/// An AppKit entry point: Cubby has no SwiftUI scenes, only its own windows.
@main
enum CubbyMain {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Test and snapshot runs (APP_STORE set) never touch the real menu bar.
    let model = AppModel(backend: Store.isOverridden ? FakeVisibility() : NativeVisibility())
    private var chevron: Chevron?
    private(set) var permission: PermissionWindow?
    private(set) var settings: SettingsWindow?
    private(set) var bar: CubbyBar?
    private let capture = CaptureMonitor()
    private var hover: HoverWatcher?
    /// Starts checking for updates as soon as Cubby launches (not in test runs).
    private lazy var updater = Updater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--icloud-probe") { ICloudProbe.run(); return }
        NSApp.mainMenu = MainMenu.make()
        let testRun = Store.isOverridden
        if !testRun, !FolderCheck.passes() { return }

        let permission = PermissionWindow(model: model) { [weak self] in
            Task { await self?.model.refresh() }
        }
        self.permission = permission
        let settings = SettingsWindow(model: model)
        self.settings = settings
        let chevron = Chevron(model: model, openPermission: { permission.show() }, openSettings: { settings.show() })
        self.chevron = chevron
        let bar = CubbyBar(model: model, openSettings: { settings.show() })
        self.bar = bar
        chevron.toggleBar = { bar.toggle() }
        bar.chevronFrame = { chevron.frameOnScreen }
        model.onChange = { chevron.update() }

        if testRun {
            SeedData.useIfRequested(model: model)
            SelfTest.runIfRequested(model: model, bar: bar)
            Snapshot.runIfRequested(delegate: self)
            return
        }

        FocusBridge.model = model
        model.updater = updater
        let iCloud = ICloudSync(model: model)
        model.iCloud = iCloud
        model.onSaved = { [weak iCloud] in iCloud?.schedulePush() }
        if model.state.syncWithICloud { Task { await iCloud.setEnabled(true) } }
        watchWorkspace()
        HotKeys.shared.onPress = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleHidden: Task { await self.model.handle(.shortcut) }
            case .openBar: self.bar?.show(selectFirst: true)
            }
        }
        model.registerShortcuts()
        model.changes.restart()
        let hover = HoverWatcher(model: model)
        self.hover = hover
        model.onHoverSettingChange = { hover.setEnabled($0) }
        hover.setEnabled(model.state.showOnHover)
        if model.hasAccess {
            Task {
                await model.refresh()
                await model.resumeHideAgain()
            }
        } else {
            MenuBarScanner.registerForAccess()
            permission.show()
        }
    }

    /// cubby://bar opens the Cubby bar (Shortcuts, scripts, tests); cubby://settings opens Settings.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "cubby" {
            switch url.host {
            case "bar": bar?.show()
            case "settings": settings?.show()
            default: break
            }
        }
    }

    /// Opening Cubby again (Finder, Spotlight, Dock) opens Settings: the
    /// chevron can be out of sight, behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings?.show()
        return false
    }

    /// Settings… in the main menu (⌘, while a Cubby window is in front).
    @objc func showSettings(_ sender: Any?) { settings?.show() }

    /// Launches and quits change which apps must be on the list; wake and
    /// display changes may drop the held list (S-011 checks this).
    private func watchWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.model.appLaunched() } }
        }
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.model.apply() } }
        }
        // S-011: hold the list again after sleep, a session switch, or a display change.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.screensDidWakeNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { _ = Task { await self?.model.reassert() } }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.model.reassert() } }
        }
        // S-013: show every app once when a microphone or camera turns on.
        capture.onStart = { [weak self] in
            _ = Task { await self?.model.captureStarted() }
        }
        capture.onStop = { [weak self] in
            _ = Task { await self?.model.captureEnded() }
        }
        capture.start()
    }

    /// Quit Cubby: every icon comes back before the process exits.
    func applicationWillTerminate(_ notification: Notification) {
        model.prepareToQuit()
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}
