import Foundation
import Testing
@testable import CubbyKit

private let rules: [String: AppRule] = [
    "a": AppRule(bundleID: "a", name: "A", section: .shown),
    "b": AppRule(bundleID: "b", name: "B", section: .hidden),
    "c": AppRule(bundleID: "c", name: "C", section: .hidden),
]

@Test func captureRemembersEverySection() {
    let profile = Profile.capture(name: "Work", from: rules)
    #expect(profile.sections == ["a": .shown, "b": .hidden, "c": .hidden])
}

@Test func switchingAppliesNamedAppsAndKeepsTheRest() {
    let presenting = Profile(name: "Presenting", sections: ["a": .alwaysHidden, "gone": .shown])
    let result = presenting.applied(to: rules)
    #expect(result["a"]?.section == .alwaysHidden)
    #expect(result["b"]?.section == .hidden)
    #expect(result["gone"] == nil)
}

@Test func newProfilesGetTheFirstFreeName() {
    #expect(Profile.nextName(after: []) == "Profile 1")
    #expect(Profile.nextName(after: [Profile(name: "Profile 1", sections: [:])]) == "Profile 2")
}

@Test func profilesAreSavedAndOldFilesLoad() throws {
    var state = CubbyState()
    state.profiles = [Profile.capture(name: "Work", from: rules)]
    state.currentProfile = state.profiles[0].id
    let loaded = try JSONDecoder().decode(CubbyState.self, from: JSONEncoder().encode(state))
    #expect(loaded.profiles == state.profiles && loaded.currentProfile == state.currentProfile)
    let old = try JSONDecoder().decode(CubbyState.self, from: Data(#"{"mode":"hiding"}"#.utf8))
    #expect(old.profiles.isEmpty && old.currentProfile == nil)
}
