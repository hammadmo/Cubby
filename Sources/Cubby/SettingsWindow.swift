import AppKit
import SwiftUI

/// The Settings window. Cubby is a menu bar app with no SwiftUI scene that
/// can open SwiftUI's Settings scene, so it hosts SettingsView in its own window.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    var nsWindow: NSWindow? { window }

    func show() {
        if window == nil {
            let view = SettingsView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: controller)
            window.title = "Cubby Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("CubbySettings")
            window.center()
            window.delegate = self
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        Task { await model.refresh() }
    }

    /// Edit › Undo in Settings undoes section changes (⌘Z, ⇧⌘Z).
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { model.undo }

    func close() {
        window?.close()
    }
}
