import Foundation
import Testing
@testable import CubbyKit

@Test func firstLookOnlySetsABaseline() {
    var detector = ChangeDetector()
    let shown = detector.observe("a", texts: ["CPU 10%"], now: .now)
    #expect(!shown)
}

@Test func aChangeShowsThenTheCooldownHoldsOff() {
    var detector = ChangeDetector(cooldown: 60)
    let start = Date(timeIntervalSince1970: 1_000)
    _ = detector.observe("a", texts: ["1"], now: start)
    let first = detector.observe("a", texts: ["2"], now: start.addingTimeInterval(2))
    let duringCooldown = detector.observe("a", texts: ["3"], now: start.addingTimeInterval(30))
    let after = detector.observe("a", texts: ["4"], now: start.addingTimeInterval(70))
    #expect(first)
    #expect(!duringCooldown)
    #expect(after)
}

@Test func noChangeNoShow() {
    var detector = ChangeDetector()
    _ = detector.observe("a", texts: ["x"], now: .now)
    let shown = detector.observe("a", texts: ["x"], now: .now)
    #expect(!shown)
}

@Test func oldRulesWithoutTheFlagLoad() throws {
    let json = #"{"bundleID":"x","name":"X","section":"hidden"}"#
    let rule = try JSONDecoder().decode(AppRule.self, from: Data(json.utf8))
    #expect(rule.showWhenChanged == false)
}
