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
            case .showing: ShowingSettings()
            case .profiles: ProfileSettings()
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
    case apps, general, showing, profiles, shortcuts, appearance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: "Apps"
        case .general: "General"
        case .showing: "Showing"
        case .profiles: "Profiles"
        case .shortcuts: "Shortcuts"
        case .appearance: "Appearance"
        }
    }

    var symbol: String {
        switch self {
        case .apps: "menubar.rectangle"
        case .general: "gearshape"
        case .showing: "eye"
        case .profiles: "rectangle.stack"
        case .shortcuts: "keyboard"
        case .appearance: "paintpalette"
        }
    }
}
