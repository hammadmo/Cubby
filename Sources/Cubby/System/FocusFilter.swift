import AppIntents
import CubbyKit
import Foundation

/// Switch profiles with a Focus. The user adds this filter to a Focus in
/// System Settings › Focus › Focus Filters and picks a profile. macOS runs
/// perform() when that Focus turns on (with the profile) and when it turns
/// off (with no profile), in Cubby's process.
struct CubbyFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Set Cubby Profile"
    static let description = IntentDescription("Switches Cubby to a profile while this Focus is on, and back when it ends.")

    @Parameter(title: "Profile")
    var profile: ProfileEntity?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(profile?.name ?? "No profile")")
    }

    func perform() async throws -> some IntentResult {
        await FocusBridge.focusChanged(to: profile?.id)
        return .result()
    }
}

/// A Cubby profile as App Intents sees it, for the filter's Profile menu.
struct ProfileEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Profile"
    static let defaultQuery = ProfileQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProfileQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [ProfileEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    /// Read from the saved file, so System Settings can list profiles even while Cubby isn't running.
    func suggestedEntities() async throws -> [ProfileEntity] {
        CubbyState.load(from: Store.url).profiles.map { ProfileEntity(id: $0.id, name: $0.name) }
    }
}

/// Hands Focus changes from App Intents to the running model.
@MainActor
enum FocusBridge {
    static weak var model: AppModel?

    static func focusChanged(to profile: UUID?) async {
        log.notice("focus filter: \(profile?.uuidString ?? "Focus ended", privacy: .public)")
        await model?.focusChanged(to: profile)
    }
}
