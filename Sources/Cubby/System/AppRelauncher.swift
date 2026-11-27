import AppKit

/// Quits apps politely and opens them again, so they pick up a new icon spacing.
enum AppRelauncher {
    static func relaunch(_ bundles: [String]) async {
        for bundle in bundles {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first,
                  let url = app.bundleURL else { continue }
            app.terminate()
            // Wait up to 5 seconds for it to quit; an app asking to save keeps running.
            for _ in 0..<50 where !app.isTerminated {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard app.isTerminated else {
                log.notice("relaunch: \(bundle, privacy: .public) didn't quit")
                continue
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        }
    }
}
