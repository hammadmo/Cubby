import Foundation
import CubbyKit

/// Sample apps for snapshots and the self-test: APP_SEED=1 with APP_STORE in /tmp.
/// Every field set here is something the user sets in the app: sections
/// (Settings › Apps). Running state, icon counts, and unnamed apps come from
/// real apps, so the samples include each of them.
@MainActor
enum SeedData {
    static let icons: [MenuBarIcon] = [
        MenuBarIcon(bundleID: "com.example.weather", appName: "Weather Strip", pid: 101),
        MenuBarIcon(bundleID: "com.example.vpn", appName: "Tunnel VPN", pid: 102),
        MenuBarIcon(bundleID: "com.example.stats", appName: "Stats", pid: 103),
        MenuBarIcon(bundleID: "com.example.stats", appName: "Stats", pid: 103),
        MenuBarIcon(bundleID: "com.example.stats", appName: "Stats", pid: 103),
        MenuBarIcon(bundleID: "com.example.clipboard", appName: "Clipboard History", pid: 104),
        MenuBarIcon(bundleID: "com.example.drive", appName: "Cloud Drive", pid: 105),
        MenuBarIcon(bundleID: "com.example.battery", appName: "Battery Limiter", pid: 106, appPath: "/Users/me/Applications/Battery Limiter.app"),
        MenuBarIcon(bundleID: "com.example.longname", appName: "A Menu Bar App With a Very Long Name That Truncates", pid: 107),
        MenuBarIcon(bundleID: nil, appName: "Mystery Helper", pid: 108),
    ]

    static let rules: [AppRule] = [
        AppRule(bundleID: "com.example.weather", name: "Weather Strip", section: .shown),
        AppRule(bundleID: "com.example.vpn", name: "Tunnel VPN", section: .shown),
        AppRule(bundleID: "com.example.battery", name: "Battery Limiter", section: .shown),
        AppRule(bundleID: "com.example.stats", name: "Stats", section: .hidden, showWhenChanged: true),
        AppRule(bundleID: "com.example.clipboard", name: "Clipboard History", section: .hidden),
        AppRule(bundleID: "com.example.longname", name: "A Menu Bar App With a Very Long Name That Truncates", section: .hidden),
        AppRule(bundleID: "com.example.drive", name: "Cloud Drive", section: .alwaysHidden),
        AppRule(bundleID: "com.example.sync", name: "Old Sync Tool", section: .alwaysHidden),
    ]

    static func useIfRequested(model: AppModel) {
        guard ProcessInfo.processInfo.environment["APP_SEED"] == "1" else { return }
        guard Store.isOverridden else {
            print("APP_SEED ignored: APP_STORE must be a file in /tmp")
            return
        }
        model.useSampleApps(icons, rules: rules)
        // Two profiles, as made with Add Profile in Settings › Profiles.
        model.addProfile(named: "Work")
        model.addProfile(named: "Presenting")
        Task { await model.refresh() }
    }
}
