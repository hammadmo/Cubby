import AppKit
import CubbyKit
import SwiftUI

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
            Toggle("Sync sections with iCloud", isOn: Binding(
                get: { model.state.syncWithICloud },
                set: { on in Task { await model.setSyncWithICloud(on) } }
            ))
            if let problem = model.iCloud?.problem, model.state.syncWithICloud {
                Text(problem).foregroundStyle(.red)
            }
        } footer: {
            Text("Keeps each app's section the same on every Mac signed in to your Apple Account. The newest change wins.")
                .foregroundStyle(.secondary)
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
            Toggle("Show all apps when the microphone or camera turns on", isOn: Binding(
                get: { model.state.showAllOnCapture },
                set: { model.setShowAllOnCapture($0) }
            ))
        } footer: {
            Text("While apps are hidden, macOS also hides the indicator that names the app using them.")
                .foregroundStyle(.secondary)
        }
        if let updater = model.updater, updater.isAvailable {
            Section {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { updater.checksAutomatically },
                    set: { updater.checksAutomatically = $0 }
                ))
                Button("Check for Updates…") { updater.checkForUpdates() }
            } footer: {
                Text("Cubby checks its GitHub releases. Updates are signed and notarized, and installed only when you agree.")
                    .foregroundStyle(.secondary)
            }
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
