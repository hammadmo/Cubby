import AppKit
import CubbyKit

/// Sync sections with iCloud, through iCloud key-value storage (one key holds
/// every app's section and change time). Needs the Developer ID build with
/// Signing/*.provisionprofile; other builds report that iCloud is unavailable.
@Observable
final class ICloudSync {
    static let key = "sections"

    /// Why syncing can't run right now, or nil when it can.
    private(set) var problem: String?
    @ObservationIgnored private let model: AppModel
    @ObservationIgnored var read: () -> Data? = { NSUbiquitousKeyValueStore.default.data(forKey: ICloudSync.key) }
    @ObservationIgnored var write: (Data) -> Bool = { data in
        NSUbiquitousKeyValueStore.default.set(data, forKey: ICloudSync.key)
        return NSUbiquitousKeyValueStore.default.synchronize()
    }
    @ObservationIgnored var signedIn: () -> Bool = { FileManager.default.ubiquityIdentityToken != nil }
    @ObservationIgnored var pushDelay: Duration = .seconds(1)
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var pushTask: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
    }

    func setEnabled(_ on: Bool) async {
        on ? await start() : stop()
    }

    private func start() async {
        guard signedIn() else {
            problem = "Sign in to iCloud in System Settings to sync sections."
            return
        }
        problem = nil
        if observer == nil, !Store.isOverridden {
            observer = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { _ = Task { await self?.pull() } }
            }
        }
        await pull()
        pushNow()
    }

    private func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        pushTask?.cancel()
        problem = nil
    }

    /// Merges iCloud's copy into this Mac; newer changes win per app.
    func pull() async {
        guard let data = read(), let remote = SectionSync.decode(data) else { return }
        let merged = SectionSync.merge(rules: model.state.rules, stamps: model.state.sectionStamps, remote: remote)
        guard merged.changed || merged.stamps != model.state.sectionStamps else { return }
        log.notice("icloud: merged \(remote.count) apps, sections changed: \(merged.changed)")
        await model.takeMergedSections(rules: merged.rules, stamps: merged.stamps)
    }

    /// After a save, publish this Mac's sections (a second later, so a burst of changes writes once).
    func schedulePush() {
        guard model.state.syncWithICloud, problem == nil else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: self?.pushDelay ?? .seconds(1))
            guard !Task.isCancelled else { return }
            self?.pushNow()
        }
    }

    private func pushNow() {
        let snapshot = SectionSync.snapshot(rules: model.state.rules, stamps: model.state.sectionStamps)
        guard let data = SectionSync.encode(snapshot) else { return }
        if !write(data) {
            problem = "Unable to use iCloud in this copy of Cubby."
            log.error("icloud: synchronize() returned false")
        }
    }
}
