import CubbyKit
import Foundation

/// Icon spacing (Settings › General) and the Relaunch Apps sheet that follows a change.
@Observable
final class SpacingSettings {
    /// Test runs never read or change the Mac's real spacing.
    var current: IconSpacing = Store.isOverridden ? .standard : SpacingDefaults.current
    /// Apps to offer a relaunch after a change; non-nil shows the sheet.
    var relaunchOffer: [MenuBarApp]?
    @ObservationIgnored var write: (IconSpacing) -> Void = { SpacingDefaults.write($0) }
    @ObservationIgnored var relaunch: ([String]) async -> Void = { await AppRelauncher.relaunch($0) }

    /// Writes the new spacing and offers to relaunch `apps` that are running.
    func set(_ spacing: IconSpacing, apps: [MenuBarApp]) {
        guard spacing != current else { return }
        current = spacing
        write(spacing)
        let candidates = apps.filter { $0.isRunning && $0.bundleID != nil }
        relaunchOffer = candidates.isEmpty ? nil : candidates
    }

    func relaunchOffered() async {
        guard let offer = relaunchOffer else { return }
        relaunchOffer = nil
        await relaunch(offer.compactMap(\.bundleID))
    }
}

/// Open at login (Settings › General).
@Observable
final class LoginSettings {
    /// As macOS reports it. Test runs never touch the real login items.
    var state: LoginItem.State = Store.isOverridden ? .off : LoginItem.state
    var error: String?
    @ObservationIgnored var setItem: (Bool) -> LoginItem.State? = { LoginItem.set($0) }

    func set(_ on: Bool) {
        error = nil
        if let new = setItem(on) {
            state = new
        } else {
            error = "Unable to change Open at login."
            if !Store.isOverridden { state = LoginItem.state }
        }
    }
}
