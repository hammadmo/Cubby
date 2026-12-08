import AppKit
import CubbyKit

/// Self-test checks for M1 and M2: hide, show, sections, new apps, restarts, quitting, wake, hide again, mic, drag-to-section.
extension SelfTest {
    static func run(model: AppModel, fake: FakeVisibility) async {
        let me = model.me
        var running = Set(SeedData.icons.compactMap(\.bundleID)).union([me, "com.example.unseen"])
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        model.env.running = { running }
        await model.refresh()

        // S-001
        check("S-001 /Applications counts", ApplicationsFolder.contains("/Applications/Cubby.app"))
        check("S-001 ~/Applications does not", !ApplicationsFolder.contains(NSHomeDirectory() + "/Applications/Cubby.app"))
        check("S-001 this copy runs from /Applications", ApplicationsFolder.contains(Bundle.main.bundlePath))

        // S-004
        check("S-004 apps are grouped by bundle id", model.apps.first { $0.bundleID == "com.example.stats" }?.iconCount == 3)
        check("S-004 an app with no bundle id gets its own row", model.unnamedApps.count == 1)
        check("S-004 a remembered app that quit says Not running",
              model.apps.first { $0.bundleID == "com.example.sync" }?.isRunning == false)

        // S-005
        await model.setMode(.hiding)
        let hidden = fake.lastActivated ?? []
        check("S-005 hiding keeps Cubby first", hidden.first == me)
        check("S-005 hiding keeps Shown apps", hidden.contains("com.example.weather"))
        check("S-005 hiding keeps apps Cubby has never seen", hidden.contains("com.example.unseen"))
        check("S-005 hiding drops Hidden and Always Hidden apps",
              !hidden.contains("com.example.stats") && !hidden.contains("com.example.drive"))

        // S-006
        await model.toggle()
        let shown = fake.lastActivated ?? []
        check("S-006 showing brings Hidden apps back", model.mode == .showing && shown.contains("com.example.stats"))
        check("S-006 showing keeps Always Hidden apps out", !shown.contains("com.example.drive"))
        check("S-005 a new list is activated before the old one is invalidated",
              Array(fake.log.suffix(2)) == ["activate", "invalidate"] && fake.live == 1)
        await model.toggle(showAll: true)
        check("S-006 Option-click shows everything (no list held)", model.status == .idle && fake.live == 0)

        // S-007
        await model.setMode(.hiding)
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) {
            await model.setSection(.shown, for: stats)
            check("S-007 a section change re-applies the list", fake.lastActivated?.contains("com.example.stats") == true)
            model.undo.undo()
            try? await Task.sleep(for: .milliseconds(100))
            check("S-007 ⌘Z undoes the section change", model.state.section(of: "com.example.stats") == .hidden)
        } else {
            check("S-007 sample app exists", false)
        }

        // S-008
        model.setNewAppsGoTo(.hidden)
        running.insert("com.example.newcomer")
        let withNewcomer = SeedData.icons + [MenuBarIcon(bundleID: "com.example.newcomer", appName: "Newcomer", pid: 200)]
        model.env.scan = { withNewcomer }
        await model.apply()
        check("S-008 a just-launched app stays visible until placed", fake.lastActivated?.contains("com.example.newcomer") == true)
        await model.refresh()
        check("S-008 it then gets the New apps go to section", model.state.section(of: "com.example.newcomer") == .hidden)
        check("S-008 and hides", fake.lastActivated?.contains("com.example.newcomer") == false)
        model.setNewAppsGoTo(.shown)

        // S-009
        let reloaded = CubbyState.load(from: Store.url)
        check("S-009 rules survive a restart", reloaded.rules == model.state.rules)
        check("S-009 the chevron state survives a restart", reloaded.mode == .hiding)

        // S-005 failure paths
        fake.isAvailable = false
        await model.setMode(.showing)
        await model.setMode(.hiding)
        check("S-005 an unavailable engine hides nothing", model.status == .unavailable && fake.live == 0)
        fake.isAvailable = true
        fake.fails = true
        await model.apply()
        if case .failed = model.status { check("S-005 a failed activate hides nothing", fake.live == 0) } else {
            check("S-005 a failed activate reports failure", false)
        }
        fake.fails = false
        await model.apply()
        check("S-005 the next apply recovers", fake.live == 1)

        // S-011
        await model.setMode(.hiding)
        let before = fake.log.count
        await model.reassert()
        check("S-011 wake re-holds the list, new before old",
              Array(fake.log.dropFirst(before)) == ["activate", "invalidate"] && fake.live == 1)

        // S-012
        model.hideAgainUnit = .milliseconds(20)
        model.setHideAgainAfter(5)
        model.env.isMenuBarBusy = { false }
        await model.toggle()
        check("S-012 a click shows Hidden apps", model.mode == .showing)
        try? await Task.sleep(for: .milliseconds(250))
        check("S-012 they hide again after the delay", model.mode == .hiding)
        var busy = true
        model.env.isMenuBarBusy = { busy }
        await model.toggle()
        try? await Task.sleep(for: .milliseconds(300))
        check("S-012 the delay starts over while the menu bar is busy", model.mode == .showing)
        busy = false
        try? await Task.sleep(for: .milliseconds(250))
        check("S-012 and hides once it is free", model.mode == .hiding)
        model.setHideAgainAfter(0)
        await model.toggle()
        try? await Task.sleep(for: .milliseconds(250))
        check("S-012 Never keeps them shown", model.mode == .showing)
        await model.setMode(.hiding)

        // S-013
        model.setShowAllOnCapture(true)
        await model.captureStarted()
        check("S-013 a capture start shows every app", model.mode == .showingAll && fake.live == 0)
        await model.toggle()
        check("S-013 hiding again while capture continues stays hidden", model.mode == .hiding && fake.live == 1)
        model.setShowAllOnCapture(false)
        await model.captureStarted()
        check("S-013 the setting off leaves apps hidden", model.mode == .hiding)
        model.setShowAllOnCapture(true)
        await model.captureStarted()
        await model.captureEnded()
        check("S-013 when the mic and camera turn off, apps hide again", model.mode == .hiding)
        await model.setMode(.showing)
        await model.captureEnded()
        check("S-013 capture ending leaves apps the user showed alone", model.mode == .showing)
        // Launch with apps still showing from last time: Hide again after runs.
        model.hideAgainUnit = .milliseconds(20)
        model.setHideAgainAfter(5)
        model.env.isMenuBarBusy = { false }
        await model.resumeHideAgain()
        try? await Task.sleep(for: .milliseconds(250))
        check("S-009 apps showing at launch leave after Hide again after", model.mode == .hiding)
        model.setHideAgainAfter(10)

        // S-029
        func layout(_ positions: [String: Double]) -> [MenuBarIcon] {
            SeedData.icons.map { icon in
                var copy = icon
                copy.x = icon.bundleID.flatMap { positions[$0] } ?? 50
                return copy
            } + [MenuBarIcon(bundleID: me, appName: "Cubby", pid: getpid(), x: 500)]
        }
        model.hideAgainUnit = .seconds(60)
        await model.setMode(.showing)
        model.env.scan = { layout(["com.example.weather": 700, "com.example.stats": 300]) }
        await model.setMode(.hiding)
        check("S-029 the first look only records sides", model.state.section(of: "com.example.stats") == .hidden
              && model.state.sides["com.example.stats"] == .left)
        await model.setMode(.showing)
        model.env.scan = { layout(["com.example.weather": 700, "com.example.stats": 800]) }
        await model.setMode(.hiding)
        check("S-029 dragging right of the chevron makes an app Shown", model.state.section(of: "com.example.stats") == .shown)
        check("S-029 and it stays out of the hide list", fake.lastActivated?.contains("com.example.stats") == true)
        await model.setMode(.showing)
        model.env.scan = { layout(["com.example.weather": 100, "com.example.stats": 800]) }
        await model.setMode(.hiding)
        check("S-029 dragging left of the chevron makes an app Hidden", model.state.section(of: "com.example.weather") == .hidden)
        if let weather = model.apps.first(where: { $0.bundleID == "com.example.weather" }) {
            await model.setSection(.shown, for: weather)
        }
        await model.setMode(.showing)
        await model.setMode(.hiding)
        check("S-029 a section picked in Settings wins over where the icon sits", model.state.section(of: "com.example.weather") == .shown)
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) { await model.setSection(.hidden, for: stats) }

        // S-010
        model.prepareToQuit()
        check("S-010 quitting lets go of the list", fake.live == 0 && model.status == .idle)
    }
}
