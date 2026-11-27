import Foundation

/// One icon another app put in the menu bar, as Accessibility reports it.
public struct MenuBarIcon: Equatable, Sendable {
    public var bundleID: String?
    public var appName: String
    public var pid: Int32
    /// Where the app runs from. macOS hides apps outside /Applications whenever Cubby hides.
    public var appPath: String?
    /// The icon's left edge in screen points, from Accessibility. Stale for icons macOS is hiding.
    public var x: Double?

    public init(bundleID: String?, appName: String, pid: Int32, appPath: String? = nil, x: Double? = nil) {
        self.bundleID = bundleID
        self.appName = appName
        self.pid = pid
        self.appPath = appPath
        self.x = x
    }
}

/// One row in Settings › Apps: an app with one or more icons.
public struct MenuBarApp: Identifiable, Equatable, Sendable {
    /// The bundle id, or "pid:<n>" for an app macOS can't name.
    public var id: String
    public var bundleID: String?
    public var name: String
    public var iconCount: Int
    public var isRunning: Bool
    /// False for an app macOS can't keep visible while Cubby hides: no bundle
    /// id, or running from outside /Applications.
    public var canStayShown: Bool

    public init(id: String, bundleID: String?, name: String, iconCount: Int, isRunning: Bool, canStayShown: Bool = true) {
        self.id = id
        self.bundleID = bundleID
        self.name = name
        self.iconCount = iconCount
        self.isRunning = isRunning
        self.canStayShown = canStayShown
    }
}

public enum Inventory {
    /// macOS's own icon owners. macOS keeps their icons visible, so they get no row.
    public static let systemOwners: Set<String> = [
        "com.apple.MenuBarAgent", "com.apple.controlcenter", "com.apple.systemuiserver",
        "com.apple.TextInputMenuAgent", "com.apple.Spotlight", "com.apple.notificationcenterui",
    ]

    /// Groups icons by app, skips Cubby and macOS's own icons, keeps apps with
    /// no bundle id as their own rows, and adds remembered apps that aren't running.
    /// `running` decides whether a remembered app is running: while Cubby hides
    /// an app, macOS removes its icons from Accessibility, so icons alone can't.
    /// `iconCounts` remembers how many icons an app had when last seen.
    public static func apps(from icons: [MenuBarIcon], rules: [String: AppRule], me: String,
                            running: Set<String> = [], iconCounts: [String: Int] = [:]) -> [MenuBarApp] {
        var byID: [String: MenuBarApp] = [:]
        var order: [String] = []
        for icon in icons {
            if let bundle = icon.bundleID, bundle == me || systemOwners.contains(bundle) { continue }
            let id = icon.bundleID ?? "pid:\(icon.pid)"
            if byID[id] == nil {
                order.append(id)
                let inApplications = icon.appPath.map(ApplicationsFolder.contains) ?? true
                byID[id] = MenuBarApp(id: id, bundleID: icon.bundleID, name: icon.appName, iconCount: 0, isRunning: true,
                                      canStayShown: icon.bundleID != nil && inApplications)
            }
            byID[id]?.iconCount += 1
        }
        for rule in rules.values where byID[rule.bundleID] == nil {
            order.append(rule.bundleID)
            let isRunning = running.contains(rule.bundleID)
            byID[rule.bundleID] = MenuBarApp(id: rule.bundleID, bundleID: rule.bundleID, name: rule.name,
                                             iconCount: isRunning ? max(iconCounts[rule.bundleID] ?? 1, 1) : 0, isRunning: isRunning)
        }
        return order.compactMap { byID[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Rules for apps that have icons but no section yet.
    public static func newRules(for apps: [MenuBarApp], existing: [String: AppRule], newAppsGoTo: MenuSection) -> [AppRule] {
        apps.compactMap { app in
            guard let bundle = app.bundleID, app.isRunning, existing[bundle] == nil else { return nil }
            return AppRule(bundleID: bundle, name: app.name, section: newAppsGoTo)
        }
    }
}
