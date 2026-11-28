import CubbyKit
import SwiftUI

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
