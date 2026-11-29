import AppKit
import CubbyKit

/// Cubby's own icon in the menu bar. Click: show or hide Hidden apps.
/// Option-click: show everything. Right-click or Control-click: the menu.
final class Chevron: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let model: AppModel
    private let openPermission: () -> Void
    private let openSettings: () -> Void
    /// Set by AppDelegate once the Cubby bar exists.
    var toggleBar: (() -> Void)?

    init(model: AppModel, openPermission: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.model = model
        self.openPermission = openPermission
        self.openSettings = openSettings
        // A new icon lands at the far left of the icons, which on a notched Mac
        // is under the notch. On first launch, ask for the spot next to Control
        // Center; after that macOS keeps wherever the user ⌘-drags it.
        let positionKey = "NSStatusItem Preferred Position \(Self.autosaveName)"
        if UserDefaults.standard.object(forKey: positionKey) == nil {
            UserDefaults.standard.set(0, forKey: positionKey)
        }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        item.autosaveName = Self.autosaveName
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Cubby")
        }
        update()
    }

    static let autosaveName = "CubbyChevron"

    /// The chevron's frame on screen, for placing the Cubby bar under it.
    var frameOnScreen: NSRect? {
        guard let window = item.button?.window, window.isVisible else { return nil }
        return window.frame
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
        if model.chevronOpensBar && model.mode == .hiding { return "Open Cubby Bar (Option-click shows every app)" }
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
        guard let event = NSApp.currentEvent else { log.notice("chevron: no event"); return }
        log.notice("chevron click type=\(event.type.rawValue) opensBar=\(self.model.chevronOpensBar) access=\(self.model.hasAccess)")
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showMenu()
            return
        }
        guard model.hasAccess else { openPermission(); return }
        let showAll = event.modifierFlags.contains(.option)
        // In bar mode a click opens the bar, unless apps are showing in the
        // menu bar (hover, the mic, Option-click): then it hides them again.
        if model.chevronOpensBar && !showAll && model.mode == .hiding {
            toggleBar?()
            return
        }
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
        let bar = menu.addItem(withTitle: "Open Cubby Bar", action: #selector(openBarFromMenu), keyEquivalent: "")
        bar.target = self
        bar.isEnabled = model.hasAccess
        if !model.profiles.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "Profiles"))
            for profile in model.profiles {
                let item = menu.addItem(withTitle: profile.name, action: #selector(switchProfile(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = profile.id
                item.state = model.currentProfile?.id == profile.id ? .on : .off
                item.isEnabled = model.hasAccess
            }
        }
        menu.addItem(.separator())
        if model.updater?.isAvailable == true {
            menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        }
        let settings = menu.addItem(withTitle: "Settings…", action: #selector(settingsFromMenu), keyEquivalent: ",")
        settings.target = self
        let quit = menu.addItem(withTitle: "Quit Cubby", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func allowAccess() { openPermission() }
    @objc private func checkForUpdates() { model.updater?.checkForUpdates() }
    @objc private func openBarFromMenu() { toggleBar?() }
    @objc private func switchProfile(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        Task { await model.switchToProfile(id) }
    }
    @objc private func settingsFromMenu() { openSettings() }
    @objc private func toggleFromMenu() {
        Task { await model.toggle() }
    }
}
