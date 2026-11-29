import Foundation
import Sparkle

/// In-app updates with Sparkle. Cubby reads its feed from the latest GitHub
/// release (appcast.xml, published by tools/release.sh), and every update is
/// checked against the EdDSA key in Info.plist (SUPublicEDKey) before install.
/// Test and snapshot runs never start it.
@Observable
final class Updater {
    @ObservationIgnored private let controller: SPUStandardUpdaterController?

    init() {
        let ready = !Store.isOverridden
            && Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil
            && Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
        controller = ready ? SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil) : nil
    }

    /// False in test runs and in builds without update keys.
    var isAvailable: Bool { controller != nil }

    /// Check for Updates… in the chevron menu.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Settings › General › Check for updates automatically.
    var checksAutomatically: Bool {
        get {
            access(keyPath: \.checksAutomatically)
            return controller?.updater.automaticallyChecksForUpdates ?? false
        }
        set {
            withMutation(keyPath: \.checksAutomatically) {
                controller?.updater.automaticallyChecksForUpdates = newValue
            }
        }
    }
}
