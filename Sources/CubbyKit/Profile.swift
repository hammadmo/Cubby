import Foundation

/// A named set of sections, like Work or Presenting.
public struct Profile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// Each app's section, by bundle id.
    public var sections: [String: MenuSection]

    public init(id: UUID = UUID(), name: String, sections: [String: MenuSection]) {
        self.id = id
        self.name = name
        self.sections = sections
    }

    /// Stands for "no profile was current" in beforeFocus.
    public static let noneID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// A profile of how the apps are sorted right now.
    public static func capture(name: String, from rules: [String: AppRule]) -> Profile {
        Profile(name: name, sections: rules.mapValues(\.section))
    }

    /// The rules after switching to this profile. Apps it names take its section;
    /// apps it doesn't name keep theirs. Apps Cubby no longer knows are skipped,
    /// since a rule needs the app's name.
    public func applied(to rules: [String: AppRule]) -> [String: AppRule] {
        var result = rules
        for (bundle, section) in sections where result[bundle] != nil {
            result[bundle]?.section = section
        }
        return result
    }

    /// "Profile 2", "Profile 3", … the first name not taken.
    public static func nextName(after profiles: [Profile]) -> String {
        let taken = Set(profiles.map(\.name))
        return (1...).lazy.map { "Profile \($0)" }.first { !taken.contains($0) }!
    }
}
