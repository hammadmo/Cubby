import CubbyKit
import Foundation

/// Show when hovering: the pointer resting on the menu bar shows Hidden apps;
/// leaving starts Hide again after. HoverWatcher reports zone changes here.
final class HoverReveal {
    weak var model: AppModel?
    /// How long the pointer rests in the menu bar before apps come back.
    var delay: Duration = .seconds(HoverZone.restDelay)
    private var task: Task<Void, Never>?
    private var inZone = false
    private var shownByHover = false

    /// The pointer entered or left the menu bar strip.
    func pointer(inZone: Bool) {
        guard inZone != self.inZone, let model else { return }
        self.inZone = inZone
        log.notice("hover: pointer \(inZone ? "entered" : "left", privacy: .public) (shownByHover=\(self.shownByHover))")
        if inZone {
            guard model.state.showOnHover, model.mode == .hiding else { return }
            task = Task { [weak self] in
                try? await Task.sleep(for: self?.delay ?? .seconds(0.4))
                guard let self, let model = self.model, !Task.isCancelled, self.inZone, model.mode == .hiding else { return }
                self.shownByHover = true
                await model.setMode(.showing)
            }
        } else {
            task?.cancel()
            task = nil
            if shownByHover {
                shownByHover = false
                model.scheduleHideAgain()
            }
        }
    }
}
