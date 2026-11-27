import AppKit
import CubbyKit

/// Cubby's own icon in the menu bar. Click: show or hide Hidden apps.
/// Option-click: show everything. Right-click or Control-click: the menu.
final class Chevron: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let model: AppModel
    private let openPermission: () -> Void
    private let openSettings: () -> Void

    init(model: AppModel, openPermission: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.model = model
        self.openPermission = openPermission
        self.openSettings = openSettings
        super.init()
        item.autosaveName = "CubbyChevron"
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Cubby")
        }
        update()
    }

    /// Redraws the chevron for the current mode and status.
    func update() {
        guard let button = item.button else { return }
        let problem = problemText
        let hiding = model.mode == .hiding
        let symbol = problem != nil ? "exclamationmark.triangle" : (hiding ? "chevron.left" : "chevron.right")
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Cubby")
        button.image?.isTemplate = true
        button.toolTip = problem ?? tooltip
        button.setAccessibilityValue(hiding ? "Hidden apps hidden" : "Hidden apps showing")
    }

    private var tooltip: String {
        if model.hiddenAppCount == 0 { return "No apps are in Hidden. Choose some in Settings." }
        return model.mode == .hiding ? "Show Hidden Apps (Option-click to include Always Hidden)" : "Hide Hidden Apps"
    }

    /// Why hiding doesn't work right now, or nil.
    private var problemText: String? {
        switch model.status {
        case .unavailable: "Unable to hide apps on this version of macOS"
        case .failed: "Unable to hide apps. Cubby will try again on the next click."
        default: nil
        }
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showMenu()
            return
        }
        guard model.hasAccess else { openPermission(); return }
        let showAll = event.modifierFlags.contains(.option)
        Task { await model.toggle(showAll: showAll) }
    }

    private func showMenu() {
        let menu = NSMenu()
        if !model.hasAccess {
            menu.addItem(withTitle: "Allow Accessibility…", action: #selector(allowAccess), keyEquivalent: "").target = self
        }
        if let problem = problemText {
            let line = menu.addItem(withTitle: problem, action: nil, keyEquivalent: "")
            line.isEnabled = false
        }
        let title = model.mode == .hiding ? "Show Hidden Apps" : "Hide Hidden Apps"
        let toggle = menu.addItem(withTitle: title, action: #selector(toggleFromMenu), keyEquivalent: "")
        toggle.target = self
        toggle.isEnabled = model.hasAccess
        menu.addItem(.separator())
        let settings = menu.addItem(withTitle: "Settings…", action: #selector(settingsFromMenu), keyEquivalent: ",")
        settings.target = self
        let quit = menu.addItem(withTitle: "Quit Cubby", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func allowAccess() { openPermission() }
    @objc private func settingsFromMenu() { openSettings() }
    @objc private func toggleFromMenu() {
        Task { await model.toggle() }
    }
}
