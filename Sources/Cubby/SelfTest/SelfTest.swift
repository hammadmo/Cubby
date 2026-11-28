import AppKit
import CubbyKit

/// Self-test for agents: runs the app's real model on sample apps and a fake
/// backend, prints PASS or FAIL per check, and quits with exit code 0 or 1.
/// The checks live in this folder, one file per milestone (SelfTest+Core,
/// +Bar, +System, +M7), as extensions that call `check`.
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

    /// Holds a real allow-list of every running app (so nothing visibly hides), then releases it.
    static func runRealEngine() async {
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

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    static func finish(code: Int32) {
        exitCode = code
        NSApp.terminate(nil)
    }
}
