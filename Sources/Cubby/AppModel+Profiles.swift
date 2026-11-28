import CubbyKit
import Foundation

/// Profiles (Settings › Profiles and the chevron menu): named sets of sections.
extension AppModel {
    var profiles: [Profile] { state.profiles }

    /// The profile switched to last, if it still exists.
    var currentProfile: Profile? {
        state.currentProfile.flatMap { id in state.profiles.first { $0.id == id } }
    }

    /// Saves how the apps are sorted now as a new profile, and makes it current.
    @discardableResult
    func addProfile(named name: String? = nil) -> Profile {
        let profile = Profile.capture(name: name ?? Profile.nextName(after: state.profiles), from: state.rules)
        updateState {
            $0.profiles.append(profile)
            $0.currentProfile = profile.id
        }
        return profile
    }

    func renameProfile(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        updateState { state in
            if let index = state.profiles.firstIndex(where: { $0.id == id }) { state.profiles[index].name = trimmed }
        }
    }

    func deleteProfile(_ id: UUID) {
        updateState { state in
            state.profiles.removeAll { $0.id == id }
            if state.currentProfile == id { state.currentProfile = nil }
        }
    }

    /// Applies a profile's sections (apps it doesn't name keep theirs), re-holds
    /// the list once, and remembers the choice.
    func switchToProfile(_ id: UUID) async {
        guard let profile = state.profiles.first(where: { $0.id == id }) else { return }
        updateState { state in
            state.rules = profile.applied(to: state.rules)
            state.currentProfile = id
        }
        log.notice("profile: switched to \(profile.name, privacy: .public)")
        watchForChanges()
        await apply()
    }

    /// Saves the current sections into the current profile (after editing them in Settings).
    func updateCurrentProfile() {
        guard let id = state.currentProfile else { return }
        updateState { state in
            if let index = state.profiles.firstIndex(where: { $0.id == id }) {
                state.profiles[index].sections = state.rules.mapValues(\.section)
            }
        }
    }
}
