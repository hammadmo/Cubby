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
    private var spaceObserver: NSObjectProtocol?

    init(model: AppModel, openSettings: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
    }

    var isOpen: Bool { panel?.isVisible == true }
    var nsWindow: NSWindow? { panel }

    func toggle() { isOpen ? close() : show() }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        place(panel)
        panel.orderFrontRegardless()
        panel.makeKey()
        watchForDismissal()
        // Refresh the list (new apps, quit apps) while the bar is open.
        Task { await model.refresh(); if let panel = self.panel, panel.isVisible { place(panel) } }
    }

    func close() {
        panel?.orderOut(nil)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
    }

    private func makePanel() -> BarPanel {
        let view = CubbyBarView(
            open: { [weak self] app in self?.open(app) },
            openSettings: { [weak self] in self?.close(); self?.openSettings() }
        )
        .environment(model)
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
        panel.onEscape = { [weak self] in self?.close() }
        panel.setAccessibilityLabel("Cubby bar")
        return panel
    }

    /// Under the chevron, centered on it, kept on screen, just below the menu bar.
    private func place(_ panel: BarPanel) {
        guard let screen = NSScreen.main, let content = panel.contentView else { return }
        let size = content.fittingSize
        let barHeight = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
        let anchor = model.chevronX.map { $0 + 12 } ?? (screen.frame.maxX - 240)
        let x = min(max(anchor - size.width / 2, screen.frame.minX + Space.sm), screen.frame.maxX - size.width - Space.sm)
        let y = screen.frame.maxY - barHeight - Space.xs - size.height
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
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
                MainActor.assumeIsolated { self?.close() }
            }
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

/// A non-activating panel that can still take Escape.
final class BarPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

struct CubbyBarView: View {
    @Environment(AppModel.self) private var model
    let open: (MenuBarApp) -> Void
    let openSettings: () -> Void

    var body: some View {
        let apps = model.barApps
        HStack(spacing: Space.sm) {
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
        .padding(.horizontal, Space.md)
        .frame(height: 32)
        .glassEffect(.regular, in: .capsule)
        .padding(Space.xs)
    }
}

private struct BarIcon: View {
    @Environment(AppModel.self) private var model
    let app: MenuBarApp
    let open: (MenuBarApp) -> Void
    let openSettings: () -> Void

    var body: some View {
        Button { open(app) } label: {
            AppIcon(bundleID: app.bundleID, size: 18)
                .opacity(model.pressing == app.bundleID ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .help(app.name)
        .accessibilityLabel(app.name)
        .contextMenu {
            if let bundle = app.bundleID {
                ForEach(MenuSection.allCases) { section in
                    Button {
                        Task { await model.setSection(section, for: app) }
                    } label: {
                        if model.state.section(of: bundle) == section {
                            Label(section.title, systemImage: "checkmark")
                        } else {
                            Text(section.title)
                        }
                    }
                }
                Divider()
            }
            Button("Settings…", action: openSettings)
        }
    }
}
