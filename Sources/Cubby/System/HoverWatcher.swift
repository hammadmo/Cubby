import AppKit
import CubbyKit

/// Show when hovering: watches the pointer and tells the model when it enters
/// or leaves the menu bar strip right of the front app's menus. Runs only
/// while the option is on, and reports only changes, so moving the pointer
/// elsewhere costs a rectangle test per event.
final class HoverWatcher {
    private let model: AppModel
    private var monitors: [Any] = []
    private var activationObserver: NSObjectProtocol?
    private var menusRightEdge: CGFloat?

    init(model: AppModel) {
        self.model = model
    }

    func setEnabled(_ on: Bool) {
        on ? start() : stop()
    }

    private func start() {
        guard monitors.isEmpty else { return }
        updateMenusEdge()
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }) { monitors.append(local) }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMenusEdge() }
        }
    }

    private func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
        model.pointer(inZone: false)
    }

    private func pointerMoved() {
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) || point.y == $0.frame.maxY }) else { return }
        let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
        model.pointer(inZone: HoverZone.contains(point, screen: screen.frame, barHeight: barHeight, menusRightEdge: menusRightEdge))
    }

    /// Where the front app's menus end changes only when another app comes to the front.
    private func updateMenusEdge() {
        Task { [weak self] in
            let edge = await MenuBarScanner.frontMenusRightEdge()
            self?.menusRightEdge = edge.map { CGFloat($0) }
        }
    }
}
