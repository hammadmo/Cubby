import Foundation
import Testing
@testable import CubbyKit

private let t0 = Date(timeIntervalSince1970: 1_000)
private let rules: [String: AppRule] = [
    "a": AppRule(bundleID: "a", name: "A", section: .shown),
    "b": AppRule(bundleID: "b", name: "B", section: .hidden),
]

@Test func newerRemoteChangesWin() {
    let remote = ["a": SyncedApp(name: "A", section: .hidden, changedAt: t0.addingTimeInterval(10))]
    let result = SectionSync.merge(rules: rules, stamps: ["a": t0], remote: remote)
    #expect(result.rules["a"]?.section == .hidden && result.changed)
    #expect(result.stamps["a"] == t0.addingTimeInterval(10))
}

@Test func anOfflineMacDoesntOverwriteNewerSections() {
    let stale = ["b": SyncedApp(name: "B", section: .shown, changedAt: t0)]
    let result = SectionSync.merge(rules: rules, stamps: ["b": t0.addingTimeInterval(60)], remote: stale)
    #expect(result.rules["b"]?.section == .hidden && !result.changed)
}

@Test func appsOnlyTheOtherMacKnowsAreAdded() {
    let remote = ["c": SyncedApp(name: "C", section: .alwaysHidden, changedAt: t0)]
    let result = SectionSync.merge(rules: rules, stamps: [:], remote: remote)
    #expect(result.rules["c"]?.section == .alwaysHidden && result.rules["c"]?.name == "C" && result.changed)
}

@Test func unstampedRulesLoseToAnyRealChange() {
    let snapshot = SectionSync.snapshot(rules: rules, stamps: [:])
    #expect(snapshot["a"]?.changedAt == .distantPast)
}

@Test func changedBundlesFindsSectionChangesOnly() {
    var new = rules
    new["a"]?.section = .hidden
    new["b"]?.name = "Renamed"
    #expect(SectionSync.changedBundles(from: rules, to: new) == ["a"])
}

@Test func syncedAppsRoundTrip() throws {
    let apps = SectionSync.snapshot(rules: rules, stamps: ["a": t0])
    let data = try #require(SectionSync.encode(apps))
    #expect(SectionSync.decode(data) == apps)
}
