import AppKit
import CubbyKit
import SwiftUI

/// The Cubby bar: a glass strip under the chevron that lists hidden apps.
/// Clicking an app opens its real menu; right-click changes its section.
final class CubbyBar {
    private var panel: BarPanel?
    private let model: AppModel
    private let openSettings: () -> Void
    private var clickMonitor: Any?
    private var keyMonitors: [Any] = []
    private var spaceObserver: NSObjectProtocol?
    /// The chevron's frame, set by AppDelegate.
    var chevronFrame: (() -> NSRect?)?
    /// The app picked with the arrow keys, shown with a ring.
    let selection = BarSelection()

    init(model: AppModel, openSettings: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
    }

    var isOpen: Bool { panel?.isVisible == true }
    var nsWindow: NSWindow? { panel }

    func toggle() { if isOpen { close() } else { show() } }

    /// Whether the bar takes keyboard focus and watches clicks and keys outside it.
    /// Test runs turn this off: the self-test sends keys to the panel directly, and
    /// the person at the Mac must not type or click into a test's bar.
    var takesFocus = !Store.isOverridden

    /// Opens the bar. From a shortcut, the first app is selected for the arrow keys.
    /// Returns the background refresh, so a caller (the self-test) can wait for it.
    @discardableResult
    func show(selectFirst: Bool = false) -> Task<Void, Never> {
        selection.query = ""
        selection.bundle = selectFirst ? orderedApps.first?.bundleID : nil
        let panel = self.panel ?? makePanel()
        self.panel = panel
        place(panel)
        panel.orderFrontRegardless()
        if takesFocus {
            panel.makeKey()
            watchForDismissal()
        }
        log.notice("bar show at \(NSStringFromRect(panel.frame), privacy: .public) key=\(panel.isKeyWindow) chevronX=\(self.model.chevronX ?? -1)")
        // Refresh the list (new apps, quit apps) while the bar is open.
        return Task {
            await model.refresh()
            // SwiftUI lays out the new list on the next pass; measure after it.
            try? await Task.sleep(for: .milliseconds(50))
            if let panel = self.panel, panel.isVisible {
                if selectFirst, selection.bundle == nil { selection.bundle = orderedApps.first?.bundleID }
                place(panel)
                log.notice("bar placed at \(NSStringFromRect(panel.frame), privacy: .public) chevron=\(NSStringFromRect(self.chevronFrame?() ?? .zero), privacy: .public)")
            }
        }
    }

    func close() {
        if isOpen { log.notice("bar close") }
        panel?.orderOut(nil)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        keyMonitors.forEach(NSEvent.removeMonitor)
        keyMonitors = []
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
    }

    private func makePanel() -> BarPanel {
        let view = CubbyBarView(
            open: { [weak self] app in self?.open(app) },
            openSettings: { [weak self] in self?.close(); self?.openSettings() }
        )
        .environment(model)
        .environment(selection)
        .themed()
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = [.intrinsicContentSize]
        let panel = BarPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.contentView = hosting
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.onEscape = { [weak self] in _ = self?.handle(.escape) }
        panel.onKey = { [weak self] key in self?.handle(key) ?? false }
        panel.isSearching = { [weak self] in !(self?.selection.query.isEmpty ?? true) }
        panel.setAccessibilityLabel("Cubby bar")
        return panel
    }

    /// Under the chevron, centered on it, kept on screen, just below the menu bar.
    private func place(_ panel: BarPanel) {
        guard let screen = NSScreen.main, let content = panel.contentView else { return }
        let size = content.fittingSize
        let barHeight = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
        // The chevron's own window first; Accessibility's position next; then the right side.
        let anchor = chevronFrame?().map(\.midX) ?? model.chevronX.map { $0 + 12 } ?? (screen.frame.maxX - 240)
        let x = min(max(anchor - size.width / 2, screen.frame.minX + Space.sm), screen.frame.maxX - size.width - Space.sm)
        let y = screen.frame.maxY - barHeight - Space.xs - size.height
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }

    /// Hidden apps then Always Hidden apps, in the order the bar shows them.
    var orderedApps: [MenuBarApp] { model.barApps.hidden + model.barApps.alwaysHidden }

    /// What the bar shows now: every app, or the matches for what was typed, best first.
    var visibleApps: [MenuBarApp] {
        selection.query.isEmpty ? orderedApps : AppSearch.rank(model.searchableApps, query: selection.query) { $0.name }
    }

    /// Typing narrows the bar, ⌫ edits, Escape clears the text and then closes,
    /// ← → move the selection, Return opens it. Returns true when handled.
    @discardableResult
    func handle(_ key: BarKey) -> Bool {
        switch key {
        case .type(let text):
            selection.query += text
            searchChanged()
            return true
        case .deleteBackward:
            guard !selection.query.isEmpty else { return true }
            selection.query.removeLast()
            searchChanged()
            return true
        case .escape:
            if selection.query.isEmpty { close() } else { selection.query = ""; searchChanged() }
            return true
        default:
            break
        }
        let apps = visibleApps
        guard !apps.isEmpty else { return false }
        let index = apps.firstIndex { $0.bundleID == selection.bundle }
        switch key {
        case .left:
            selection.bundle = apps[max((index ?? apps.count) - 1, 0)].bundleID
        case .right:
            selection.bundle = apps[min((index ?? -1) + 1, apps.count - 1)].bundleID
        case .open:
            guard let index else { return false }
            open(apps[index])
        default:
            break
        }
        return true
    }

    /// The first match is selected, and the bar resizes to the matches.
    private func searchChanged() {
        selection.bundle = visibleApps.first?.bundleID
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible else { return }
            self.place(panel)
        }
    }

    /// One click: close the bar and open the app's menu. Several icons: ask which.
    private func open(_ app: MenuBarApp) {
        guard let bundle = app.bundleID else { return }
        Task {
            var index = 0
            if app.iconCount > 1 {
                let icons = await model.iconPositions(bundle)
                guard let chosen = await chooseIcon(icons.map(\.label), for: app) else { return }
                index = chosen
            }
            close()
            await model.openApp(app, icon: index)
        }
    }

    /// A small menu that names each of an app's icons, under the pointer.
    private func chooseIcon(_ labels: [String], for app: MenuBarApp) async -> Int? {
        let menu = NSMenu(title: app.name)
        let chooser = IconChooser()
        for (index, label) in labels.enumerated() {
            let item = menu.addItem(withTitle: label, action: #selector(IconChooser.pick(_:)), keyEquivalent: "")
            item.tag = index
            item.target = chooser
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        return chooser.choice
    }

    /// Closes on a click outside the bar or a switch to another Space or full-screen app.
    private func watchForDismissal() {
        if clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated {
                    log.notice("bar: click outside")
                    self?.close()
                }
            }
            log.notice("bar: click monitor \(self.clickMonitor == nil ? "FAILED" : "on", privacy: .public)")
        }
        // Escape closes the bar whether or not it took key focus.
        if keyMonitors.isEmpty {
            if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
                if event.keyCode == 53 { MainActor.assumeIsolated { self?.close() } }
            }) { keyMonitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
                guard event.keyCode == 53 else { return event }
                MainActor.assumeIsolated { _ = self?.handle(.escape) }
                return nil
            }) { keyMonitors.append(local) }
        }
        if spaceObserver == nil {
            spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        }
    }
}

private final class IconChooser: NSObject {
    var choice: Int?
    @objc func pick(_ sender: NSMenuItem) { choice = sender.tag }
}

enum BarKey: Equatable {
    case left, right, open, deleteBackward, escape
    case type(String)
}

@Observable
final class BarSelection {
    var bundle: String?
    /// What the user typed to search the bar; empty shows every app.
    var query = ""
}

/// A non-activating panel that can still take keys: Escape, ← →, Return.
final class BarPanel: NSPanel {
    var onEscape: (() -> Void)?
    var onKey: ((BarKey) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    /// Whether the user is typing a search (Space then types a space instead of opening).
    var isSearching: () -> Bool = { false }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        let key: BarKey? = switch event.keyCode {
        case 123: .left
        case 124: .right
        case 36, 76: .open  // Return, Enter
        case 49: isSearching() ? .type(" ") : .open  // Space
        case 51: .deleteBackward
        case 53: .escape
        default:
            if flags.isEmpty, let text = event.characters, !text.isEmpty,
               text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700 }) {
                .type(text)
            } else {
                nil
            }
        }
        if let key, onKey?(key) == true { return }
        super.keyDown(with: event)
    }
}

struct CubbyBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(BarSelection.self) private var selection
    let open: (MenuBarApp) -> Void
    let openSettings: () -> Void

    var body: some View {
        let apps = model.barApps
        HStack(spacing: Space.xs) {
            if !selection.query.isEmpty {
                search(in: model.searchableApps)
            } else {
                if apps.hidden.isEmpty && apps.alwaysHidden.isEmpty {
                    Text("No hidden apps are running")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Space.xs)
                }
                ForEach(apps.hidden) { BarIcon(app: $0, open: open, openSettings: openSettings) }
                if !apps.hidden.isEmpty && !apps.alwaysHidden.isEmpty {
                    Divider().frame(height: 16)
                }
                ForEach(apps.alwaysHidden) { BarIcon(app: $0, open: open, openSettings: openSettings) }
            }
        }
        .padding(.horizontal, Space.md)
        .frame(height: 32)
        .glassEffect(.regular, in: .capsule)
        .padding(Space.xs)
    }

    /// While typing: what was typed, then the matches, best first.
    @ViewBuilder
    private func search(in apps: [MenuBarApp]) -> some View {
        let matches = AppSearch.rank(apps, query: selection.query) { $0.name }
        Label(selection.query, systemImage: "magnifyingglass")
            .lineLimit(1)
            .padding(.trailing, Space.xs)
            .accessibilityLabel("Search: \(selection.query)")
        if matches.isEmpty {
            Text("No apps match “\(selection.query)”")
                .foregroundStyle(.secondary)
        }
        ForEach(matches) { app in
            HStack(spacing: Space.xs) {
                BarIcon(app: app, open: open, openSettings: openSettings)
                // A Shown app isn't hidden: say so, so the result isn't confusing.
                if let bundle = app.bundleID, model.state.section(of: bundle) == .shown {
                    Text("Shown")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, Space.xs)
                }
            }
        }
    }
}

private struct BarIcon: View {
    @Environment(AppModel.self) private var model
    @Environment(BarSelection.self) private var selection
    let app: MenuBarApp
    let open: (MenuBarApp) -> Void
    let openSettings: () -> Void

    var body: some View {
        Button { open(app) } label: {
            AppIcon(bundleID: app.bundleID, size: 18)
                .opacity(model.pressing == app.bundleID ? 0.5 : 1)
                .padding(Space.xs)
                .overlay {
                    if selection.bundle == app.bundleID {
                        RoundedRectangle(cornerRadius: Space.sm).strokeBorder(.tint, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selection.bundle == app.bundleID ? .isSelected : [])
        .help(app.name)
        .accessibilityLabel(app.name)
        .contextMenu {
            if let bundle = app.bundleID {
                // Toggles render as native checkmark items in a menu.
                ForEach(MenuSection.allCases) { section in
                    Toggle(section.title, isOn: Binding(
                        get: { model.state.section(of: bundle) == section },
                        set: { on in if on { Task { await model.setSection(section, for: app) } } }
                    ))
                }
                Divider()
            }
            Button("Settings…", action: openSettings)
        }
    }
}
