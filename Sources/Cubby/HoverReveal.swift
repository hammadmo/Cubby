import CubbyKit
import Foundation

/// Show when hovering: the timing half. It decides when the pointer has rested
/// on the menu bar long enough, and when it left; `Showing` (CubbyKit) decides
/// what that does. HoverWatcher reports zone changes here.
final class HoverReveal {
    weak var model: AppModel?
    /// How long the pointer rests in the menu bar before apps come back.
    var delay: Duration = .seconds(HoverZone.restDelay)
    private var task: Task<Void, Never>?
    private var inZone = false

    /// The pointer entered or left the menu bar strip.
    func pointer(inZone: Bool) {
        guard inZone != self.inZone, let model else { return }
        self.inZone = inZone
        log.notice("hover: pointer \(inZone ? "entered" : "left", privacy: .public)")
        if inZone {
            // Nothing to show: don't start the rest timer.
            guard model.state.showOnHover, model.mode == .hiding else { return }
            task = Task { [weak self] in
                try? await Task.sleep(for: self?.delay ?? .seconds(0.4))
                guard let self, let model = self.model, !Task.isCancelled, self.inZone else { return }
                await model.handle(.hoverRested(enabled: model.state.showOnHover))
            }
        } else {
            task?.cancel()
            task = nil
            Task { await model.handle(.pointerLeft) }
        }
    }
}
