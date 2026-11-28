import Foundation

/// One app's section as stored in iCloud, with when it last changed.
public struct SyncedApp: Codable, Equatable, Sendable {
    public var name: String
    public var section: MenuSection
    public var changedAt: Date

    public init(name: String, section: MenuSection, changedAt: Date) {
        self.name = name
        self.section = section
        self.changedAt = changedAt
    }
}

/// Sync sections with iCloud: every Mac keeps a change time per app, and when
/// two Macs disagree the newer change wins. A Mac that was offline therefore
/// can't overwrite sections that changed elsewhere in the meantime.
public enum SectionSync {
    /// What this Mac publishes: every app with a rule and its change time.
    /// Apps changed before sync existed get the distant past, so any real change wins.
    public static func snapshot(rules: [String: AppRule], stamps: [String: Date]) -> [String: SyncedApp] {
        rules.mapValues { SyncedApp(name: $0.name, section: $0.section, changedAt: stamps[$0.bundleID] ?? .distantPast) }
    }

    /// Merges iCloud's copy into this Mac's rules. Returns the new rules and
    /// stamps, and whether any section here changed.
    public static func merge(rules: [String: AppRule], stamps: [String: Date], remote: [String: SyncedApp])
        -> (rules: [String: AppRule], stamps: [String: Date], changed: Bool) {
        var rules = rules
        var stamps = stamps
        var changed = false
        for (bundle, theirs) in remote {
            let mine = stamps[bundle] ?? .distantPast
            guard theirs.changedAt > mine else { continue }
            if var rule = rules[bundle] {
                if rule.section != theirs.section { changed = true }
                rule.section = theirs.section
                rules[bundle] = rule
            } else {
                rules[bundle] = AppRule(bundleID: bundle, name: theirs.name, section: theirs.section)
                changed = true
            }
            stamps[bundle] = theirs.changedAt
        }
        return (rules, stamps, changed)
    }

    /// The bundle ids whose section differs between two sets of rules.
    public static func changedBundles(from old: [String: AppRule], to new: [String: AppRule]) -> Set<String> {
        Set(new.compactMap { bundle, rule in old[bundle]?.section == rule.section ? nil : bundle })
    }

    public static func encode(_ apps: [String: SyncedApp]) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return try? encoder.encode(apps)
    }

    public static func decode(_ data: Data) -> [String: SyncedApp]? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try? decoder.decode([String: SyncedApp].self, from: data)
    }
}
