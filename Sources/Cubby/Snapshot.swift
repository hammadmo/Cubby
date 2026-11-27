import AppKit
import IOKit.pwr_mgt
import SwiftUI

/// Screenshot mode for agents.
///   APP_STORE=/tmp/test.json APP_SEED=1 APP_SNAPSHOT=/tmp/shots ~/Applications/Cubby.app/Contents/MacOS/Cubby
/// writes settings-<tab>-light.png and -dark.png for every Settings tab, plus
/// permission-*.png and wrong-folder-*.png, then quits.
/// Each PNG gets a <page>-<mode>-layout.json with the grid probes (tools/check-layout.swift).
/// APP_SNAPSHOT_PAGES=settings-apps,permission limits the pages.
/// Add APP_ACCENT=<id> to see the pages in another accent.
enum Snapshot {
    static func runIfRequested(delegate: AppDelegate) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        // Snapshots never run against the real rules file.
        guard Store.isOverridden else {
            print("SNAPSHOT refused: set APP_STORE to a file in /tmp")
            NSApp.terminate(nil)
            return
        }
        let model = delegate.model
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        func wanted(_ page: String) -> Bool { only?.contains(page) ?? true }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1.5))

            if only == nil || SettingsTab.allCases.contains(where: { wanted("settings-\($0.rawValue)") }) {
                delegate.settings?.show()
                try? await Task.sleep(for: .seconds(1))
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    for tab in SettingsTab.allCases where wanted("settings-\(tab.rawValue)") {
                        model.settingsTab = tab
                        try? await Task.sleep(for: .seconds(0.8))
                        capture(to: "\(dir)/settings-\(tab.rawValue)-\(mode).png", window: delegate.settings?.nsWindow)
                    }
                }
                delegate.settings?.close()
            }
            if wanted("settings-apps-states") {
                delegate.settings?.show()
                model.settingsTab = .apps
                // Opening Settings refreshes the apps; let that finish before changing state.
                try? await Task.sleep(for: .seconds(1))
                for (name, setup) in [("noaccess", { model.hasAccess = false }),
                                      ("empty", { model.hasAccess = true; model.clearForSnapshot() })] {
                    setup()
                    for mode in ["light", "dark"] {
                        NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                        try? await Task.sleep(for: .seconds(0.8))
                        capture(to: "\(dir)/settings-apps-\(name)-\(mode).png", window: delegate.settings?.nsWindow)
                    }
                }
                delegate.settings?.close()
            }
            if wanted("relaunch-sheet") {
                delegate.settings?.show()
                model.settingsTab = .general
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    model.spacing.relaunchOffer = model.apps.filter { $0.isRunning && $0.bundleID != nil }
                    try? await Task.sleep(for: .seconds(1))
                    // The sheet is its own window attached to Settings: capture it directly.
                    capture(to: "\(dir)/relaunch-sheet-\(mode).png", window: delegate.settings?.nsWindow?.attachedSheet)
                    model.spacing.relaunchOffer = nil
                    try? await Task.sleep(for: .seconds(0.5))
                }
                delegate.settings?.close()
            }
            if wanted("permission") {
                delegate.permission?.show()
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/permission-\(mode).png", window: delegate.permission?.nsWindow)
                }
                delegate.permission?.close()
            }
            if wanted("cubby-bar") {
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    delegate.bar?.show()
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/cubby-bar-\(mode).png", window: delegate.bar?.nsWindow, byRegion: true)
                    delegate.bar?.close()
                }
            }
            if wanted("cubby-bar-search") {
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    delegate.bar?.show(selectFirst: true)
                    try? await Task.sleep(for: .seconds(0.8))
                    delegate.bar?.handle(.type("cl"))
                    try? await Task.sleep(for: .seconds(0.5))
                    capture(to: "\(dir)/cubby-bar-search-\(mode).png", window: delegate.bar?.nsWindow)
                    delegate.bar?.handle(.type("zz"))
                    try? await Task.sleep(for: .seconds(0.5))
                    capture(to: "\(dir)/cubby-bar-nomatch-\(mode).png", window: delegate.bar?.nsWindow)
                    delegate.bar?.handle(.escape)
                    delegate.bar?.handle(.type("s"))
                    try? await Task.sleep(for: .seconds(0.5))
                    capture(to: "\(dir)/cubby-bar-search-shown-\(mode).png", window: delegate.bar?.nsWindow)
                    delegate.bar?.close()
                }
            }
            if wanted("wrong-folder") {
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    // An alert draws only inside its modal session: capture from a
                    // timer that runs in that session, then end it.
                    let alert = FolderCheck.makeAlert()
                    let path = "\(dir)/wrong-folder-\(mode).png"
                    let timer = Timer(timeInterval: 0.8, repeats: false) { _ in
                        MainActor.assumeIsolated {
                            capture(to: path, window: alert.window, byRegion: true)
                            NSApp.abortModal()
                        }
                    }
                    RunLoop.main.add(timer, forMode: .modalPanel)
                    alert.runModal()
                }
            }
            print("SNAPSHOT done \(dir)")
            NSApp.terminate(nil)
        }
    }

    /// Captures the real window with screencapture, so glass, sidebars, and
    /// materials look exactly as on screen. That needs Screen Recording
    /// permission for the app that started this one (your terminal, or Claude).
    /// Without it, falls back to drawing the view hierarchy, which leaves
    /// sidebars and glass blank.
    /// `byRegion` captures the window's screen rectangle instead of the window
    /// itself, for alerts, which `screencapture -l` returns blank.
    private static func capture(to path: String, window: NSWindow? = nil, byRegion: Bool = false) {
        // Another app can hide this one while snapshots run (computer use hides
        // apps it does not control). Hidden windows cannot be captured.
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = window ?? NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else {
            print("SNAPSHOT no window")
            return
        }
        // Active, like a window someone is using: real accent colors and focus rings.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        // The first capture of a run sometimes misses the window. Try three times.
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            if byRegion, let screen = window.screen ?? NSScreen.main {
                let frame = window.frame
                let top = screen.frame.maxY - frame.maxY
                shot.arguments = ["-x", "-R", "\(Int(frame.minX)),\(Int(top)),\(Int(frame.width)),\(Int(frame.height))", path]
            } else {
                shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            }
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, sidebars and glass are blank)")
        }
    }
}
