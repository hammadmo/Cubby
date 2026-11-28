import AppKit
import CubbyKit

/// Self-test for agents: runs the app's real model on sample apps and a fake
/// backend, prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   tools/selftest.sh                       (fake backend: the menu bar is untouched)
///   CUBBY_REAL_ENGINE=1 tools/selftest.sh   also holds a real allow-list for a moment
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel, bar: CubbyBar?) {
        guard requested else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden, let fake = model.hider.backend as? FakeVisibility else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        Task {
            await run(model: model, fake: fake)
            await runBar(model: model, fake: fake, bar: bar)
            await runKeyboard(model: model, bar: bar, fake: fake)
            runSystem(model: model)
            await runChanges(model: model, fake: fake)
            await runSpacing(model: model)
            await runHover(model: model)
            await runProfiles(model: model, fake: fake)
            await runICloud(model: model)
            if ProcessInfo.processInfo.environment["CUBBY_REAL_ENGINE"] == "1" { await runRealEngine() }
            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func run(model: AppModel, fake: FakeVisibility) async {
        let me = model.me
        var running = Set(SeedData.icons.compactMap(\.bundleID)).union([me, "com.example.unseen"])
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        model.running = { running }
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
        model.scan = { withNewcomer }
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
        model.isMenuBarBusy = { false }
        await model.toggle()
        check("S-012 a click shows Hidden apps", model.mode == .showing)
        try? await Task.sleep(for: .milliseconds(250))
        check("S-012 they hide again after the delay", model.mode == .hiding)
        var busy = true
        model.isMenuBarBusy = { busy }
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
        model.scan = { layout(["com.example.weather": 700, "com.example.stats": 300]) }
        await model.setMode(.hiding)
        check("S-029 the first look only records sides", model.state.section(of: "com.example.stats") == .hidden
              && model.state.sides["com.example.stats"] == .left)
        await model.setMode(.showing)
        model.scan = { layout(["com.example.weather": 700, "com.example.stats": 800]) }
        await model.setMode(.hiding)
        check("S-029 dragging right of the chevron makes an app Shown", model.state.section(of: "com.example.stats") == .shown)
        check("S-029 and it stays out of the hide list", fake.lastActivated?.contains("com.example.stats") == true)
        await model.setMode(.showing)
        model.scan = { layout(["com.example.weather": 100, "com.example.stats": 800]) }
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

    private static func runBar(model: AppModel, fake: FakeVisibility, bar: CubbyBar?) async {
        let me = model.me
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        await model.setMode(.hiding)

        // S-015
        let apps = model.barApps
        check("S-015 the bar lists running Hidden apps", Set(apps.hidden.compactMap(\.bundleID))
              == ["com.example.stats", "com.example.clipboard", "com.example.longname"])
        check("S-015 then running Always Hidden apps, not quit ones", apps.alwaysHidden.compactMap(\.bundleID) == ["com.example.drive"])
        if let bar {
            bar.show()
            try? await Task.sleep(for: .milliseconds(300))
            let panel = bar.nsWindow as? NSPanel
            check("S-015 the bar is a non-activating panel above the menu bar",
                  panel?.styleMask.contains(.nonactivatingPanel) == true && panel?.level.rawValue == NSWindow.Level.mainMenu.rawValue + 1)
            check("S-015 it joins all Spaces", panel?.collectionBehavior.contains(.canJoinAllSpaces) == true)
            // S-018
            panel?.cancelOperation(nil)
            check("S-018 Escape closes the bar", !bar.isOpen)
        }

        // S-016
        model.setChevronOpensBar(true)
        check("S-016 the click setting is saved", CubbyState.load(from: Store.url).chevronOpensBar == true)
        let before = fake.log.count
        bar?.toggle()
        check("S-016 opening the bar leaves the list alone", fake.log.count == before)
        bar?.close()
        model.setChevronOpensBar(false)

        // S-017
        var presses: [[String]] = []
        var results: [IconPress] = [.behindNotch, .pressed]
        model.iconPositions = { _ in [("Stats CPU", 300)] }
        model.pressIcon = { _, _, _, _ in
            presses.append(fake.lastActivated ?? [])
            return results.isEmpty ? .pressed : results.removeFirst()
        }
        model.isMenuBarBusy = { false }
        model.hideAgainUnit = .milliseconds(20)
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) {
            await model.openApp(stats)
        }
        check("S-017 first the app joins the current list", presses.first?.contains("com.example.stats") == true
              && presses.first?.contains("com.example.weather") == true)
        check("S-017 under the notch, only Cubby and the app", presses.dropFirst().first == [me, "com.example.stats"])
        check("S-017 afterwards the app hides again", fake.lastActivated?.contains("com.example.stats") == false && fake.live == 1)

        // S-019
        if let clip = model.apps.first(where: { $0.bundleID == "com.example.clipboard" }) {
            await model.setSection(.shown, for: clip)
        }
        check("S-019 a section changed from the bar leaves the bar", !model.barApps.hidden.contains { $0.bundleID == "com.example.clipboard" })
    }

    private static func runKeyboard(model: AppModel, bar: CubbyBar?, fake: FakeVisibility) async {
        // S-020
        var accepts = true
        var registered: [HotKeys.Action: Shortcut?] = [:]
        model.registerShortcut = { shortcut, action in
            guard accepts else { return false }
            registered[action] = shortcut
            return true
        }
        let optionB = Shortcut(keyCode: 11, modifiers: Shortcut.option | Shortcut.command)
        model.setShortcut(Shortcut(keyCode: 11, modifiers: 0), for: .toggleHidden)
        check("S-020 a shortcut without ⌘ ⌥ ⌃ is refused", model.shortcutErrors[.toggleHidden] != nil && model.state.toggleShortcut == nil)
        model.setShortcut(optionB, for: .toggleHidden)
        check("S-020 a good shortcut is registered and saved", registered[.toggleHidden] == optionB
              && CubbyState.load(from: Store.url).toggleShortcut == optionB && model.shortcutErrors[.toggleHidden] == nil)
        model.setShortcut(optionB, for: .openBar)
        check("S-020 the same shortcut can't do both", model.shortcutErrors[.openBar] != nil && model.state.barShortcut == nil)
        accepts = false
        model.setShortcut(Shortcut(keyCode: 12, modifiers: Shortcut.control), for: .toggleHidden)
        check("S-020 when registering fails, it says so and keeps the old one",
              model.shortcutErrors[.toggleHidden] == "Unable to use this shortcut. Try another." && model.state.toggleShortcut == optionB)
        accepts = true
        model.setShortcut(nil, for: .toggleHidden)
        check("S-020 Delete clears the shortcut", model.state.toggleShortcut == nil)
        let probe = Shortcut(keyCode: 80, modifiers: Shortcut.control | Shortcut.option | Shortcut.shift | Shortcut.command)
        check("S-020 Carbon registers a real global shortcut", HotKeys.shared.set(probe, for: .openBar))
        HotKeys.shared.set(nil, for: .openBar)

        // S-021 and S-022
        guard let bar, let panel = bar.nsWindow as? BarPanel ?? { bar.show(); return bar.nsWindow as? BarPanel }() else {
            check("S-021 the bar exists", false)
            return
        }
        bar.close()
        bar.show(selectFirst: true)
        try? await Task.sleep(for: .milliseconds(200))
        let ordered = bar.orderedApps.compactMap(\.bundleID)
        check("S-021 the shortcut opens the bar with the first app selected", bar.selection.bundle == ordered.first && bar.isOpen)
        func press(_ code: UInt16, _ characters: String = "") {
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: panel.windowNumber, context: nil, characters: characters,
                                            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) {
                panel.keyDown(with: event)
            }
        }
        press(124)
        check("S-022 → selects the next app", ordered.count < 2 || bar.selection.bundle == ordered[1])
        press(123)
        press(123)
        check("S-022 ← stops at the first app", bar.selection.bundle == ordered.first)
        var opened: String?
        model.pressIcon = { bundle, _, _, _ in opened = bundle; return .pressed }
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        check("S-022 Return opens the selected app and closes the bar", opened == ordered.first && !bar.isOpen)

        // S-030 (S-019 moved Clipboard History to Shown; put it back in the bar)
        if let clip = model.apps.first(where: { $0.bundleID == "com.example.clipboard" }) {
            await model.setSection(.hidden, for: clip)
        }
        bar.show(selectFirst: true)
        try? await Task.sleep(for: .milliseconds(200))
        press(8, "c")
        press(37, "l")
        check("S-030 typing narrows the bar to matches, best first",
              bar.visibleApps.compactMap(\.bundleID) == ["com.example.clipboard", "com.example.drive"]
              && bar.selection.bundle == "com.example.clipboard",
              "\(bar.visibleApps.compactMap(\.bundleID)) selected \(bar.selection.bundle ?? "-")")
        press(51)
        check("S-030 ⌫ edits the text", bar.selection.query == "c")
        press(7, "x")
        press(16, "y")
        check("S-030 no match leaves the bar empty", bar.visibleApps.isEmpty)
        press(53)
        check("S-030 Escape clears the text first", bar.selection.query.isEmpty && bar.isOpen)
        press(53)
        check("S-030 a second Escape closes the bar", !bar.isOpen)
        bar.show(selectFirst: true)
        try? await Task.sleep(for: .milliseconds(200))
        // A one-icon app: an app with several icons opens a "which icon?" menu that waits for a click.
        for (code, letter) in [(37, "l"), (31, "o"), (45, "n")] { press(UInt16(code), letter) }
        opened = nil
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        check("S-030 Return opens the first match", opened == "com.example.longname" && !bar.isOpen,
              "opened \(opened ?? "-") open=\(bar.isOpen) visible \(bar.visibleApps.compactMap(\.bundleID))")

        // S-031
        bar.show(selectFirst: true)
        try? await Task.sleep(for: .milliseconds(200))
        press(6, "w")
        press(14, "e")
        check("S-031 search finds Shown apps too", bar.visibleApps.compactMap(\.bundleID) == ["com.example.weather"],
              "\(bar.visibleApps.compactMap(\.bundleID))")
        bar.handle(.escape)
        press(1, "s")
        // Equal matches keep their input order (unit-tested), so Shown apps must come last in the input.
        let candidates = model.searchableApps.compactMap(\.bundleID)
        let shownStart = candidates.firstIndex { model.state.section(of: $0) == .shown } ?? candidates.count
        check("S-031 Shown apps come after hidden ones in the same rank",
              candidates[shownStart...].allSatisfy { model.state.section(of: $0) == .shown } && shownStart > 0, "\(candidates)")
        bar.handle(.escape)
        press(6, "w")
        press(14, "e")
        let activationsBefore = fake.log.count
        var waited: Bool?
        model.pressIcon = { bundle, _, _, wait in opened = bundle; waited = wait; return .pressed }
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        let newActivations = fake.log.dropFirst(activationsBefore).filter { $0 == "activate" }.count
        check("S-031 opening a Shown app presses it in place, with no lift",
              opened == "com.example.weather" && waited == false && newActivations == 0,
              "opened \(opened ?? "-") waited \(String(describing: waited)) activations \(newActivations)")
    }

    private static func runSystem(model: AppModel) {
        // S-023
        var asked: Bool?
        model.login.setItem = { on in asked = on; return on ? .on : .off }
        model.login.set(true)
        check("S-023 the toggle asks macOS to open Cubby at login", asked == true && model.login.state == .on)
        model.login.setItem = { _ in .needsApproval }
        model.login.set(true)
        check("S-023 it shows when macOS wants approval", model.login.state == .needsApproval)
        model.login.setItem = { _ in nil }
        model.login.set(false)
        check("S-023 a refusal says so", model.login.error == "Unable to change Open at login.")
        // S-028
        check("S-028 Settings shows the version and build",
              GeneralSettings.version.hasPrefix("Cubby 1.0 (") && !GeneralSettings.version.contains("?"))
        model.login.error = nil
        model.login.state = .off
    }

    private static func runICloud(model: AppModel) async {
        // S-037 (an in-memory store stands in for iCloud)
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        var cloud: Data?
        let sync = ICloudSync(model: model)
        sync.read = { cloud }
        sync.write = { cloud = $0; return true }
        sync.signedIn = { true }
        sync.pushDelay = .milliseconds(20)
        model.iCloud = sync
        model.onSaved = { sync.schedulePush() }
        await model.setSyncWithICloud(true)
        check("S-037 turning sync on publishes this Mac's sections", cloud.flatMap(SectionSync.decode)?["com.example.stats"]?.section == .hidden)
        check("S-037 the setting is saved", CubbyState.load(from: Store.url).syncWithICloud)
        if let clip = model.apps.first(where: { $0.bundleID == "com.example.clipboard" }) { await model.setSection(.alwaysHidden, for: clip) }
        try? await Task.sleep(for: .milliseconds(100))
        let published = cloud.flatMap(SectionSync.decode)?["com.example.clipboard"]
        check("S-037 a section change is stamped and published", published?.section == .alwaysHidden && published?.changedAt ?? .distantPast > Date(timeIntervalSince1970: 0))
        // Another Mac changed Stats later; an offline Mac sends an old Weather change.
        var remote = cloud.flatMap(SectionSync.decode) ?? [:]
        remote["com.example.stats"] = SyncedApp(name: "Stats", section: .shown, changedAt: model.now().addingTimeInterval(3_600))
        remote["com.example.weather"] = SyncedApp(name: "Weather Strip", section: .alwaysHidden, changedAt: .distantPast)
        cloud = SectionSync.encode(remote)
        await sync.pull()
        check("S-037 a newer change from another Mac is applied", model.state.section(of: "com.example.stats") == .shown)
        check("S-037 an older change from an offline Mac is ignored", model.state.section(of: "com.example.weather") == .shown)
        sync.signedIn = { false }
        await model.setSyncWithICloud(false)
        await model.setSyncWithICloud(true)
        check("S-037 without an iCloud account it says so", sync.problem?.contains("Sign in to iCloud") == true)
        await model.setSyncWithICloud(false)
        model.iCloud = nil
        model.onSaved = nil
    }

    private static func runProfiles(model: AppModel, fake: FakeVisibility) async {
        // S-035
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        await model.setMode(.hiding)
        let work = model.addProfile(named: "Work")
        check("S-035 Add Profile saves the current sections and becomes current",
              work.sections["com.example.stats"] == .hidden && model.currentProfile?.id == work.id)
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) { await model.setSection(.shown, for: stats) }
        let presenting = model.addProfile(named: "Presenting")
        let before = fake.log.count
        await model.switchToProfile(work.id)
        check("S-035 switching applies the profile's sections", model.state.section(of: "com.example.stats") == .hidden)
        check("S-035 it re-applies the list once", fake.log.dropFirst(before).filter { $0 == "activate" }.count == 1,
              "\(Array(fake.log.dropFirst(before)))")
        check("S-035 the choice is saved", CubbyState.load(from: Store.url).currentProfile == work.id)
        await model.switchToProfile(presenting.id)
        check("S-035 switching back restores the other profile", model.state.section(of: "com.example.stats") == .shown)
        model.renameProfile(work.id, to: "  Deep Work ")
        check("S-035 Rename trims the name", model.profiles.first { $0.id == work.id }?.name == "Deep Work")
        model.deleteProfile(presenting.id)
        check("S-035 Delete removes it and clears current", model.profiles.count == 1 && model.currentProfile == nil)
        // S-036
        await model.switchToProfile(work.id)
        let beforeStats = model.state.section(of: "com.example.stats")
        let deepWork = model.addProfile(named: "Focus Profile")
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) { await model.setSection(.alwaysHidden, for: stats) }
        model.updateCurrentProfile()
        await model.switchToProfile(work.id)
        await model.focusChanged(to: deepWork.id)
        check("S-036 a Focus switches to its profile", model.currentProfile?.id == deepWork.id
              && model.state.section(of: "com.example.stats") == .alwaysHidden)
        await model.focusChanged(to: nil)
        check("S-036 when the Focus ends, the profile from before comes back", model.currentProfile?.id == work.id
              && model.state.section(of: "com.example.stats") == beforeStats && model.state.beforeFocus == nil)
        model.updateState { $0.currentProfile = nil }
        await model.focusChanged(to: deepWork.id)
        await model.focusChanged(to: nil)
        check("S-036 with no profile current before, the exact sections come back",
              model.currentProfile == nil && model.state.section(of: "com.example.stats") == beforeStats)
        model.deleteProfile(deepWork.id)
        model.deleteProfile(work.id)
    }

    private static func runHover(model: AppModel) async {
        // S-034
        model.hover.delay = .milliseconds(60)
        model.hideAgainUnit = .milliseconds(20)
        model.setHideAgainAfter(5)
        model.isMenuBarBusy = { false }
        await model.setMode(.hiding)
        model.hover.pointer(inZone: true)
        try? await Task.sleep(for: .milliseconds(150))
        check("S-034 off by default: resting does nothing", model.mode == .hiding)
        model.hover.pointer(inZone: false)
        model.setShowOnHover(true)
        check("S-034 the setting is saved", CubbyState.load(from: Store.url).showOnHover)
        model.hover.pointer(inZone: true)
        try? await Task.sleep(for: .milliseconds(20))
        model.hover.pointer(inZone: false)
        try? await Task.sleep(for: .milliseconds(120))
        check("S-034 a quick pass across the menu bar doesn't show apps", model.mode == .hiding)
        model.hover.pointer(inZone: true)
        try? await Task.sleep(for: .milliseconds(150))
        check("S-034 resting shows hidden apps", model.mode == .showing)
        try? await Task.sleep(for: .milliseconds(200))
        check("S-034 they stay while the pointer rests", model.mode == .showing)
        model.hover.pointer(inZone: false)
        try? await Task.sleep(for: .milliseconds(250))
        check("S-034 leaving starts Hide again after", model.mode == .hiding)
        model.setShowOnHover(false)
        model.setHideAgainAfter(10)
    }

    private static func runSpacing(model: AppModel) async {
        // S-025
        var written: [IconSpacing] = []
        var relaunched: [String] = []
        model.spacing.write = { written.append($0) }
        model.spacing.relaunch = { relaunched = $0 }
        model.spacing.set(.compact, apps: model.apps)
        check("S-025 Compact writes 8 and 6", written.last == .compact && IconSpacing.compact.values! == (8, 6))
        check("S-025 it offers to relaunch running apps with icons",
              model.spacing.relaunchOffer?.contains { $0.bundleID == "com.example.stats" } == true
              && model.spacing.relaunchOffer?.contains { $0.bundleID == "com.example.sync" } == false)
        await model.spacing.relaunchOffered()
        check("S-025 Relaunch Apps relaunches them", relaunched.contains("com.example.stats") && model.spacing.relaunchOffer == nil)
        model.spacing.set(.standard, apps: model.apps)
        check("S-025 Default removes the keys", written.last == .standard && IconSpacing.standard.values == nil)
        model.spacing.relaunchOffer = nil
    }

    private static func runChanges(model: AppModel, fake: FakeVisibility) async {
        // S-024
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        await model.setMode(.hiding)
        var text = "CPU 10%"
        var clock = Date(timeIntervalSince1970: 1_000)
        model.changes.texts = { _ in [text] }
        model.now = { clock }
        model.changes.revealFor = .milliseconds(300)
        await model.changes.check()
        check("S-024 the first look only sets a baseline", fake.lastActivated?.contains("com.example.stats") == false)
        text = "CPU 90%"
        clock.addTimeInterval(2)
        var shownDuring = false
        // Sample well inside the 300 ms reveal, so a busy Mac doesn't miss it.
        let watcher = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            shownDuring = fake.lastActivated?.contains("com.example.stats") == true
        }
        await model.changes.check()
        await watcher.value
        check("S-024 a text change shows the app for a moment", shownDuring)
        check("S-024 then it hides again", fake.lastActivated?.contains("com.example.stats") == false)
        text = "CPU 50%"
        clock.addTimeInterval(10)
        let before = fake.log.count
        await model.changes.check()
        check("S-024 the cooldown holds off the next change", fake.log.count == before)
    }

    /// Holds a real allow-list of every running app (so nothing visibly hides), then releases it.
    private static func runRealEngine() async {
        let real = NativeVisibility()
        check("S-005 MenuBarClientCore is available", real.isAvailable)
        guard real.isAvailable else { return }
        let everyone = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let hider = Hider(backend: real)
        let status = await hider.apply([Bundle.main.bundleIdentifier ?? ""] + everyone.sorted())
        if case .holding = status { check("S-005 the real engine holds a list", true) } else {
            check("S-005 the real engine holds a list", false, "\(status)")
        }
        hider.release()
        check("S-010 the real engine lets go", hider.status == .idle)
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    static func finish(code: Int32) {
        exitCode = code
        NSApp.terminate(nil)
    }
}
