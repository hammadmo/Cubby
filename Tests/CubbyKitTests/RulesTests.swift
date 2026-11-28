import Foundation
import Testing
@testable import CubbyKit

private let me = "com.idrmido.cubby"
private let rules: [String: AppRule] = [
    "a.shown": AppRule(bundleID: "a.shown", name: "Shown App", section: .shown),
    "b.hidden": AppRule(bundleID: "b.hidden", name: "Hidden App", section: .hidden),
    "c.always": AppRule(bundleID: "c.always", name: "Always App", section: .alwaysHidden),
]
private let running: Set<String> = ["a.shown", "b.hidden", "c.always", "d.unknown", me]

@Test func hidingKeepsShownUnknownAndCubby() {
    let list = AllowList.bundles(mode: .hiding, rules: rules, running: running, me: me)
    #expect(list == [me, "a.shown", "d.unknown"])
}

@Test func showingKeepsHiddenButNotAlwaysHidden() {
    let list = AllowList.bundles(mode: .showing, rules: rules, running: running, me: me)
    #expect(list == [me, "a.shown", "b.hidden", "d.unknown"])
}

@Test func showingAllHoldsNothing() {
    #expect(AllowList.bundles(mode: .showingAll, rules: rules, running: running, me: me) == nil)
}

@Test func nothingToHideHoldsNothing() {
    // The hidden apps aren't running, so no restriction is needed.
    #expect(AllowList.bundles(mode: .hiding, rules: rules, running: ["a.shown", me], me: me) == nil)
}

@Test("Applications folder", arguments: [
    ("/Applications/Cubby.app", true),
    ("/Applications/Utilities/Cubby.app", true),
    ("/Users/me/Applications/Cubby.app", false),
    ("/Users/me/Downloads/Cubby.app", false),
    ("/Users/me/Projects/Cubby/.build/Cubby.app", false),
    ("/Applications/../Users/me/Downloads/Cubby.app", false),
])
func applicationsFolder(_ path: String, expected: Bool) {
    #expect(ApplicationsFolder.contains(path) == expected)
}

@Test func stateRoundTripsAndNeverSavesShowAll() throws {
    var state = CubbyState()
    state.rules = rules
    state.newAppsGoTo = .hidden
    state.mode = .showingAll
    let url = FileManager.default.temporaryDirectory.appending(path: "cubby-\(UUID()).json")
    defer { try? FileManager.default.removeItem(at: url) }
    try state.save(to: url)
    let loaded = CubbyState.load(from: url)
    #expect(loaded.rules == rules)
    #expect(loaded.newAppsGoTo == .hidden)
    #expect(loaded.mode == .showing)
}

@Test func missingFileGivesDefaults() {
    let state = CubbyState.load(from: URL(fileURLWithPath: "/nonexistent/cubby.json"))
    #expect(state == CubbyState())
}

@Test func inventoryGroupsByAppAndSkipsSystemAndSelf() {
    let icons = [
        MenuBarIcon(bundleID: "com.example.statsmeter", appName: "Stats Meter", pid: 10),
        MenuBarIcon(bundleID: "com.example.statsmeter", appName: "Stats Meter", pid: 10),
        MenuBarIcon(bundleID: "com.example.statsmeter", appName: "Stats Meter", pid: 10),
        MenuBarIcon(bundleID: "io.tailscale", appName: "Tailscale", pid: 11, appPath: "/Applications/Tailscale.app"),
        MenuBarIcon(bundleID: "com.example.battery", appName: "Battery Helper", pid: 15, appPath: "/Users/me/Applications/Battery Helper.app"),
        MenuBarIcon(bundleID: "com.apple.controlcenter", appName: "Control Center", pid: 12),
        MenuBarIcon(bundleID: me, appName: "Cubby", pid: 13),
        MenuBarIcon(bundleID: nil, appName: "Mystery", pid: 14),
    ]
    let remembered = ["gone.app": AppRule(bundleID: "gone.app", name: "Gone", section: .hidden)]
    let apps = Inventory.apps(from: icons, rules: remembered, me: me)
    #expect(apps.map(\.name) == ["Battery Helper", "Gone", "Mystery", "Stats Meter", "Tailscale"])
    #expect(apps.first { $0.name == "Battery Helper" }?.canStayShown == false)
    #expect(apps.first { $0.name == "Tailscale" }?.canStayShown == true)
    #expect(apps.first { $0.name == "Mystery" }?.canStayShown == false)
    #expect(apps.first { $0.name == "Stats Meter" }?.iconCount == 3)
    #expect(apps.first { $0.name == "Gone" }?.isRunning == false)
    #expect(apps.first { $0.name == "Mystery" }?.id == "pid:14")
}

@Test func newAppsGetTheChosenSection() {
    let apps = [
        MenuBarApp(id: "x", bundleID: "x", name: "X", iconCount: 1, isRunning: true),
        MenuBarApp(id: "a.shown", bundleID: "a.shown", name: "A", iconCount: 1, isRunning: true),
        MenuBarApp(id: "pid:1", bundleID: nil, name: "N", iconCount: 1, isRunning: true),
    ]
    let new = Inventory.newRules(for: apps, existing: rules, newAppsGoTo: .hidden)
    #expect(new == [AppRule(bundleID: "x", name: "X", section: .hidden)])
}

@Test func olderFilesKeepTheirRules() throws {
    let json = #"{"rules":{"x":{"bundleID":"x","name":"X","section":"hidden"}},"mode":"hiding","newAppsGoTo":"shown"}"#
    let state = try JSONDecoder().decode(CubbyState.self, from: Data(json.utf8))
    #expect(state.rules["x"]?.section == .hidden)
    #expect(state.hideAgainAfter == 10)
    #expect(state.showAllOnCapture)
}

@Test func pressingAddsTheAppToTheCurrentList() {
    #expect(AllowList.adding("b", to: [me, "a"]) == [me, "a", "b"])
    #expect(AllowList.adding("a", to: [me, "a"]) == nil)
    #expect(AllowList.adding("a", to: nil) == nil)
}

@Test func hiddenAppsWithoutIconsStillCountAsRunning() {
    let rules = ["h": AppRule(bundleID: "h", name: "Hidden One", section: .hidden),
                 "q": AppRule(bundleID: "q", name: "Quit One", section: .hidden)]
    let apps = Inventory.apps(from: [], rules: rules, me: me, running: ["h"], iconCounts: ["h": 3])
    #expect(apps.first { $0.id == "h" }?.isRunning == true)
    #expect(apps.first { $0.id == "h" }?.iconCount == 3)
    #expect(apps.first { $0.id == "q" }?.isRunning == false)
}

@Test func spacingRoundTripsThroughItsValues() {
    #expect(IconSpacing(spacing: nil, padding: nil) == .standard)
    #expect(IconSpacing(spacing: 8, padding: 6) == .compact)
    #expect(IconSpacing(spacing: 4, padding: 2) == .tight)
    #expect(IconSpacing(spacing: 7, padding: 7) == .standard)
    #expect(IconSpacing.standard.values == nil)
}
