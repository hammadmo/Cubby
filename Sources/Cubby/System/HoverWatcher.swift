import AppKit
import CubbyKit

/// Show when hovering: checks where the pointer is 5 times a second while the
/// option is on, and tells the model when it enters or leaves the menu bar
/// strip right of the front app's menus. A global pointer monitor would wake
/// Cubby on every move anywhere (60 to 120 times a second while the mouse
/// moves); measured at 3 to 4% CPU, so Cubby samples instead.
final class HoverWatcher {
    private let model: AppModel
    private var timer: Timer?
    private var activationObserver: NSObjectProtocol?
    private var menusRightEdge: CGFloat?
    /// How often the pointer is checked. A 0.4 s rest spans at least two checks.
    static let interval: TimeInterval = 0.2

    init(model: AppModel) {
        self.model = model
    }

    func setEnabled(_ on: Bool) {
        on ? start() : stop()
    }

    private func start() {
        guard timer == nil else { return }
        updateMenusEdge()
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = Self.interval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMenusEdge() }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
        model.hover.pointer(inZone: false)
    }

    private func check() {
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) || point.y == $0.frame.maxY }) else { return }
        let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
        model.hover.pointer(inZone: HoverZone.contains(point, screen: screen.frame, barHeight: barHeight, menusRightEdge: menusRightEdge))
    }

    /// Where the front app's menus end changes only when another app comes to the front.
    private func updateMenusEdge() {
        Task { [weak self] in
            let edge = await MenuBarScanner.frontMenusRightEdge()
            self?.menusRightEdge = edge.map { CGFloat($0) }
        }
    }
}
