import AppKit
import CubbyKit
import SwiftUI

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
