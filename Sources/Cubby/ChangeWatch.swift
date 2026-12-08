import CubbyKit
import Foundation

/// Show When It Changes: while apps are hidden, reads the icon text of Hidden
/// apps the user checked, and shows one for a moment when its text changes.
/// The loop runs only while there is something to watch, with timer slack.
final class ChangeWatch {
    weak var model: AppModel?
    /// Reads an app's icon text (Accessibility); the self-test swaps it.
    var texts: (String) async -> [String] = { await MenuBarScanner.texts(ofBundle: $0) }
    /// How often the watched apps are read, and how long a changed app shows.
    var every: Duration = .seconds(3)
    var revealFor: Duration = .seconds(5)
    /// The app shown because its icon changed, if any.
    private(set) var revealing: String?
    private var detector = ChangeDetector()
    private var task: Task<Void, Never>?

    /// Starts or stops the loop for the current rules and mode.
    func restart() {
        guard let model else { return }
        let watched = model.state.rules.values.contains { $0.showWhenChanged && $0.section == .hidden }
        guard watched, model.mode == .hiding else { task?.cancel(); task = nil; return }
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                let every = self?.every ?? .seconds(3)
                try? await Task.sleep(for: every, tolerance: every / 3)
            }
        }
    }

    /// Forgets an app's last text (its option was turned off).
    func forget(_ bundle: String) {
        detector.forget(bundle)
    }

    /// One pass over the watched apps; shows the first one whose text changed.
    func check() async {
        guard let model, model.mode == .hiding, model.pressing == nil, revealing == nil else { return }
        let running = model.env.running()
        for rule in model.state.rules.values where rule.showWhenChanged && rule.section == .hidden && running.contains(rule.bundleID) {
            let texts = await texts(rule.bundleID)
            guard !texts.isEmpty else { continue }
            if detector.observe(rule.bundleID, texts: texts, now: model.env.now()) {
                log.notice("changed: \(rule.bundleID, privacy: .public)")
                revealing = rule.bundleID
                await model.showForAMoment(rule.bundleID, for: revealFor)
                revealing = nil
                return
            }
        }
    }
}
