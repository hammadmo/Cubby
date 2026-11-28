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
    /// Show this Hidden app for a few seconds when its icon text changes.
    public var showWhenChanged: Bool

    public init(bundleID: String, name: String, section: MenuSection, showWhenChanged: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.section = section
        self.showWhenChanged = showWhenChanged
    }

    private enum CodingKeys: String, CodingKey { case bundleID, name, section, showWhenChanged }

    /// showWhenChanged is optional, so rules from an older Cubby still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        name = try c.decode(String.self, forKey: .name)
        section = try c.decode(MenuSection.self, forKey: .section)
        showWhenChanged = try c.decodeIfPresent(Bool.self, forKey: .showWhenChanged) ?? false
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
    /// Seconds before shown Hidden apps leave again; 0 means never.
    public var hideAgainAfter: Int = 10
    /// Show every app once when the microphone or camera turns on, so macOS's capsule appears.
    public var showAllOnCapture: Bool = true
    /// Which side of the chevron each app sat on when Cubby last looked (drag-to-section).
    public var sides: [String: IconSide] = [:]
    /// A chevron click opens the Cubby bar instead of showing apps in the menu bar.
    /// nil until the user picks; the app then defaults by whether the Mac has a notch.
    public var chevronOpensBar: Bool?
    /// Show or hide hidden apps from any app. Empty by default.
    public var toggleShortcut: Shortcut?
    /// Open the Cubby bar from any app. Empty by default.
    public var barShortcut: Shortcut?
    /// Hidden apps come back while the pointer rests on the menu bar. Off by default.
    public var showOnHover: Bool = false
    /// Saved sets of sections, and the one switched to last.
    public var profiles: [Profile] = []
    public var currentProfile: UUID?
    /// How apps were sorted before a Focus switched profiles (its id is the
    /// profile that was current, or Profile.noneID), restored when the Focus ends.
    public var beforeFocus: Profile?
    /// Sync sections with iCloud. Off by default.
    public var syncWithICloud: Bool = false
    /// When each app's section last changed on this Mac, for merging with iCloud.
    public var sectionStamps: [String: Date] = [:]

    public static let hideAgainChoices = [0, 5, 10, 30, 60]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case rules, newAppsGoTo, mode, hideAgainAfter, showAllOnCapture, sides, chevronOpensBar, toggleShortcut, barShortcut, showOnHover, profiles, currentProfile, beforeFocus, syncWithICloud, sectionStamps
    }

    /// Every key is optional, so a file from an older Cubby keeps its rules.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rules = try c.decodeIfPresent([String: AppRule].self, forKey: .rules) ?? [:]
        newAppsGoTo = try c.decodeIfPresent(MenuSection.self, forKey: .newAppsGoTo) ?? .shown
        mode = try c.decodeIfPresent(BarMode.self, forKey: .mode) ?? .showing
        hideAgainAfter = try c.decodeIfPresent(Int.self, forKey: .hideAgainAfter) ?? 10
        showAllOnCapture = try c.decodeIfPresent(Bool.self, forKey: .showAllOnCapture) ?? true
        sides = try c.decodeIfPresent([String: IconSide].self, forKey: .sides) ?? [:]
        chevronOpensBar = try c.decodeIfPresent(Bool.self, forKey: .chevronOpensBar)
        toggleShortcut = try c.decodeIfPresent(Shortcut.self, forKey: .toggleShortcut)
        barShortcut = try c.decodeIfPresent(Shortcut.self, forKey: .barShortcut)
        showOnHover = try c.decodeIfPresent(Bool.self, forKey: .showOnHover) ?? false
        profiles = try c.decodeIfPresent([Profile].self, forKey: .profiles) ?? []
        currentProfile = try c.decodeIfPresent(UUID.self, forKey: .currentProfile)
        beforeFocus = try c.decodeIfPresent(Profile.self, forKey: .beforeFocus)
        syncWithICloud = try c.decodeIfPresent(Bool.self, forKey: .syncWithICloud) ?? false
        sectionStamps = try c.decodeIfPresent([String: Date].self, forKey: .sectionStamps) ?? [:]
    }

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

public extension AllowList {
    /// The list to hold while pressing one app's icon from the Cubby bar:
    /// the current list plus that app, or nil when nothing needs changing
    /// (nothing is held, so the app is already showing, or it's already on the list).
    static func adding(_ bundle: String, to current: [String]?) -> [String]? {
        guard let current, !current.contains(bundle) else { return nil }
        return current + [bundle]
    }
}

/// macOS 27 only applies the allow-list to apps in /Applications. An app
/// anywhere else, ~/Applications included, is hidden even when it is allowed
/// (seen with Battery Helper in ~/Applications on 27.2.1).
public enum ApplicationsFolder {
    public static func contains(_ path: String) -> Bool {
        (path as NSString).standardizingPath.hasPrefix("/Applications/")
    }
}

/// Icon spacing: the gap and selection padding macOS draws around every
/// menu bar icon (NSStatusItemSpacing, NSStatusItemSelectionPadding in the
/// current-host global domain). Measured on 27.2.1: 38, 30, and 26 pt per icon.
public enum IconSpacing: String, CaseIterable, Identifiable, Sendable {
    case standard, compact, tight

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: "Default"
        case .compact: "Compact"
        case .tight: "Tight"
        }
    }

    /// (spacing, selection padding), or nil for macOS's own default (keys removed).
    public var values: (spacing: Int, padding: Int)? {
        switch self {
        case .standard: nil
        case .compact: (8, 6)
        case .tight: (4, 2)
        }
    }

    /// The choice that matches stored values; anything unknown reads as Default.
    public init(spacing: Int?, padding: Int?) {
        self = Self.allCases.first { $0.values?.spacing == spacing && $0.values?.padding == padding } ?? .standard
    }
}
