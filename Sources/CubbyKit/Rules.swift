import Foundation

/// Where an app belongs. Cubby hides and shows whole apps (macOS 27 hides per app).
public enum MenuSection: String, Codable, CaseIterable, Identifiable, Sendable {
    case shown, hidden, alwaysHidden

    public var id: String { rawValue }

    /// The glossary name, used on every screen.
    public var title: String {
        switch self {
        case .shown: "Shown"
        case .hidden: "Hidden"
        case .alwaysHidden: "Always Hidden"
        }
    }
}

/// The section the user picked for one app.
public struct AppRule: Codable, Equatable, Sendable {
    public var bundleID: String
    public var name: String
    public var section: MenuSection

    public init(bundleID: String, name: String, section: MenuSection) {
        self.bundleID = bundleID
        self.name = name
        self.section = section
    }
}

/// What the chevron currently does to the menu bar.
public enum BarMode: String, Codable, Sendable {
    /// Hidden and Always Hidden apps are out of the menu bar.
    case hiding
    /// Hidden apps are back; Always Hidden apps stay out.
    case showing
    /// Everything is back (Option-click), until the next hide. Never saved.
    case showingAll
}

/// Everything Cubby remembers, saved as one JSON file.
public struct CubbyState: Codable, Equatable, Sendable {
    public var rules: [String: AppRule] = [:]
    /// Shown or Hidden: the section an app gets the first time Cubby sees it.
    public var newAppsGoTo: MenuSection = .shown
    public var mode: BarMode = .showing

    public init() {}

    public func section(of bundleID: String) -> MenuSection? { rules[bundleID]?.section }

    public static func load(from url: URL) -> CubbyState {
        guard let data = try? Data(contentsOf: url),
              var state = try? JSONDecoder().decode(CubbyState.self, from: data) else { return CubbyState() }
        if state.mode == .showingAll { state.mode = .showing }
        return state
    }

    public func save(to url: URL) throws {
        var copy = self
        if copy.mode == .showingAll { copy.mode = .showing }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(copy).write(to: url, options: .atomic)
    }
}

/// The list of apps macOS keeps visible. macOS 27 hides every app that is
/// missing from it, so every running app Cubby doesn't mean to hide is on it,
/// including apps Cubby has never seen.
public enum AllowList {
    /// The bundle ids to keep, or nil when nothing needs hiding (hold no restriction).
    public static func bundles(mode: BarMode, rules: [String: AppRule], running: Set<String>, me: String) -> [String]? {
        let blocked: Set<String>
        switch mode {
        case .showingAll:
            blocked = []
        case .showing:
            blocked = Set(rules.values.filter { $0.section == .alwaysHidden }.map(\.bundleID))
        case .hiding:
            blocked = Set(rules.values.filter { $0.section != .shown }.map(\.bundleID))
        }
        guard !blocked.isDisjoint(with: running) else { return nil }
        return [me] + running.subtracting(blocked).subtracting([me]).sorted()
    }
}

/// macOS only applies the allow-list to apps in an Applications folder.
public enum ApplicationsFolder {
    public static func contains(_ path: String, home: String) -> Bool {
        let standard = (path as NSString).standardizingPath
        let homeApps = (home as NSString).standardizingPath + "/Applications/"
        return standard.hasPrefix("/Applications/") || standard.hasPrefix(homeApps)
    }
}
