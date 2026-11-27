import AppKit
import CubbyKit
import SwiftUI

/// The Settings window (⌘,). One tab per topic, each a grouped Form sized to its content.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    @ViewBuilder
    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .apps: AppsSettings()
            case .general: GeneralSettings()
            case .shortcuts: ShortcutSettings()
            case .appearance: AppearanceSettings()
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case apps, general, shortcuts, appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: "Apps"
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .apps: "menubar.rectangle"
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .appearance: "paintpalette"
        }
    }
}

/// Settings › Apps: every app with a menu bar icon, grouped by section.
struct AppsSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.hasAccess {
            Section {
                ContentUnavailableView {
                    Label("Allow Accessibility", systemImage: "accessibility")
                } description: {
                    Text("Cubby needs Accessibility to see menu bar apps.")
                } actions: {
                    Button("Open Accessibility Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
            }
        } else if model.apps.isEmpty {
            Section {
                ContentUnavailableView("No Menu Bar Apps", systemImage: "menubar.rectangle",
                                       description: Text("No apps have menu bar icons right now."))
                    .frame(maxWidth: .infinity)
            }
        } else {
            ForEach(MenuSection.allCases) { section in
                let apps = model.apps(in: section)
                if !apps.isEmpty {
                    Section(section.title) {
                        ForEach(apps) { AppRow(app: $0) }
                    }
                }
            }
            if !model.unnamedApps.isEmpty {
                Section("Other") {
                    ForEach(model.unnamedApps) { AppRow(app: $0) }
                }
            }
            Section {
                EmptyView()
            } footer: {
                Text("You can also ⌘-drag an icon past the chevron while apps are showing: right is Shown, left is Hidden. macOS keeps its own icons visible, like the clock, Wi-Fi, and Control Center.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct AppRow: View {
    @Environment(AppModel.self) private var model
    let app: MenuBarApp

    var body: some View {
        if let bundle = app.bundleID {
            LabeledContent {
                HStack(spacing: Space.md) {
                    if model.state.section(of: bundle) == .hidden {
                        Toggle("Show When It Changes", isOn: Binding(
                            get: { model.state.rules[bundle]?.showWhenChanged ?? false },
                            set: { model.setShowWhenChanged($0, for: app) }
                        ))
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .help("Works for icons that show text, like counts or status. Icons that only change their picture can't be detected.")
                    }
                    Picker("Section", selection: Binding(
                        get: { model.state.section(of: bundle) ?? model.state.newAppsGoTo },
                        set: { section in Task { await model.setSection(section, for: app) } }
                    )) {
                        ForEach(MenuSection.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel(app.name)
                }
            } label: {
                label
            }
        } else {
            LabeledContent { EmptyView() } label: { label }
        }
    }

    private var label: some View {
        Label {
            VStack(alignment: .leading, spacing: 0) {
                Text(app.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(app.name)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        } icon: {
            AppIcon(bundleID: app.bundleID)
        }
        .opacity(app.isRunning ? 1 : 0.6)
    }

    private var detail: String? {
        if app.bundleID == nil { return "Can't be shown while hiding" }
        if !app.isRunning { return "Not running" }
        if !app.canStayShown { return "Hides with Hidden apps: not in /Applications" }
        return app.iconCount > 1 ? "\(app.iconCount) icons" : nil
    }
}

/// The app's Finder icon, or a placeholder for sample and unnamed apps.
struct AppIcon: View {
    let bundleID: String?
    var size: CGFloat = 20

    var body: some View {
        if let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(systemName: "app.dashed")
                .frame(width: size, height: size)
                .foregroundStyle(.secondary)
        }
    }
}

/// Settings › General.
struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    /// "Cubby 1.0 (202611272301)" from the bundle.
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "Cubby \(short) (\(build))"
    }

    var body: some View {
        content
            .sheet(isPresented: Binding(
                get: { model.spacing.relaunchOffer != nil },
                set: { if !$0 { model.spacing.relaunchOffer = nil } }
            )) {
                RelaunchSheet()
            }
    }

    @ViewBuilder
    private var content: some View {
        Section {
            Toggle("Open at login", isOn: Binding(
                get: { model.login.state != .off },
                set: { model.login.set($0) }
            ))
            if model.login.state == .needsApproval {
                LabeledContent("Allow Cubby in Login Items to finish.") {
                    Button("Open Login Items Settings") { LoginItem.openSettings() }
                }
                .foregroundStyle(.secondary)
            }
            if let error = model.login.error {
                Text(error).foregroundStyle(.red)
            }
        }
        Section {
            Picker("New apps go to", selection: Binding(
                get: { model.state.newAppsGoTo },
                set: { model.setNewAppsGoTo($0) }
            )) {
                Text(MenuSection.shown.title).tag(MenuSection.shown)
                Text(MenuSection.hidden.title).tag(MenuSection.hidden)
            }
        } footer: {
            Text("The section an app gets the first time Cubby sees its menu bar icon.")
                .foregroundStyle(.secondary)
        }
        Section {
            Picker("Clicking the chevron", selection: Binding(
                get: { model.chevronOpensBar },
                set: { model.setChevronOpensBar($0) }
            )) {
                Text("Shows hidden apps in the menu bar").tag(false)
                Text("Opens the Cubby bar").tag(true)
            }
        } footer: {
            Text("The Cubby bar lists hidden apps under the menu bar, so they stay reachable on a crowded menu bar or next to the notch.")
                .foregroundStyle(.secondary)
        }
        Section {
            Picker("Icon spacing", selection: Binding(
                get: { model.spacing.current },
                set: { model.spacing.set($0, apps: model.apps) }
            )) {
                ForEach(IconSpacing.allCases) { Text($0.title).tag($0) }
            }
        } footer: {
            Text("Tighter spacing fits more icons. Apps pick it up when they open again.")
                .foregroundStyle(.secondary)
        }
        Section {
            Picker("Hide again after", selection: Binding(
                get: { model.state.hideAgainAfter },
                set: { model.setHideAgainAfter($0) }
            )) {
                ForEach(CubbyState.hideAgainChoices, id: \.self) { seconds in
                    Text(seconds == 0 ? "Never" : "\(seconds) seconds").tag(seconds)
                }
            }
        } footer: {
            Text("Cubby waits while the pointer is in the menu bar or a menu is open.")
                .foregroundStyle(.secondary)
        }
        Section {
            Toggle("Show all apps when the microphone or camera turns on", isOn: Binding(
                get: { model.state.showAllOnCapture },
                set: { model.setShowAllOnCapture($0) }
            ))
        } footer: {
            Text("While apps are hidden, macOS also hides the indicator that names the app using them.")
                .foregroundStyle(.secondary)
        }
        Section {
        } footer: {
            Text(Self.version)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .textSelection(.enabled)
        }
    }
}

/// Settings › Shortcuts: global shortcuts that work from any app.
struct ShortcutSettings: View {
    var body: some View {
        Section {
            ShortcutRecorder(title: "Show or hide hidden apps", action: .toggleHidden)
            ShortcutRecorder(title: "Open Cubby bar", action: .openBar)
        } footer: {
            Text("These work from any app, even in full screen. In the Cubby bar, ← → move between apps and Return opens one.")
                .foregroundStyle(.secondary)
        }
    }
}

/// After an icon spacing change: offer to relaunch the apps it affects.
struct RelaunchSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Relaunch Apps?").font(.headline)
            Text("The new spacing applies to each app when it opens again. These apps quit and reopen; an app with unsaved work may ask first.")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(model.spacing.relaunchOffer ?? []) { app in
                    Label { Text(app.name) } icon: { AppIcon(bundleID: app.bundleID, size: 16) }
                }
            }
            .padding(.leading, Space.sm)
            HStack {
                Spacer()
                Button("Later") { model.spacing.relaunchOffer = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Relaunch Apps") { Task { await model.spacing.relaunchOffered() } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xl)
        .frame(width: 380)
        .noInitialFocus()
    }
}
