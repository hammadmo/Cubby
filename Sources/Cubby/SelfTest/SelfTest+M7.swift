import AppKit
import CubbyKit

/// Self-test checks for M7: hover, profiles, Focus, iCloud sync.
extension SelfTest {
    static func runHover(model: AppModel) async {
        // S-034
        model.hover.delay = .milliseconds(60)
        model.hideAgainUnit = .milliseconds(20)
        model.setHideAgainAfter(5)
        model.env.isMenuBarBusy = { false }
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

    static func runProfiles(model: AppModel, fake: FakeVisibility) async {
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

    static func runICloud(model: AppModel) async {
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
        remote["com.example.stats"] = SyncedApp(name: "Stats", section: .shown, changedAt: model.env.now().addingTimeInterval(3_600))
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
}
