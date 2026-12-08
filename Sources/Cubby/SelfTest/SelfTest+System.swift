import AppKit
import CubbyKit

/// Self-test checks for M5 and M6: open at login, version, icon spacing, Show When It Changes.
extension SelfTest {
    static func runSystem(model: AppModel) {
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
              GeneralSettings.version.hasPrefix("Cubby \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (") && !GeneralSettings.version.contains("?"))
        model.login.error = nil
        model.login.state = .off
    }

    static func runSpacing(model: AppModel) async {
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

    static func runChanges(model: AppModel, fake: FakeVisibility) async {
        // S-024
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        await model.setMode(.hiding)
        var text = "CPU 10%"
        var clock = Date(timeIntervalSince1970: 1_000)
        model.changes.texts = { _ in [text] }
        model.env.now = { clock }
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
}
