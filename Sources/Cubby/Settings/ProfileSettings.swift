import AppKit
import CubbyKit
import SwiftUI

/// Settings › Profiles: named sets of sections, switched from here or the chevron menu.
struct ProfileSettings: View {
    @Environment(AppModel.self) private var model
    @State private var deleting: Profile?

    var body: some View {
        if model.profiles.isEmpty {
            Section {
                ContentUnavailableView {
                    Label("No Profiles", systemImage: "rectangle.stack")
                } description: {
                    Text("Save how your apps are sorted now, then switch between profiles from the chevron menu.")
                } actions: {
                    Button("Add Profile") { model.addProfile() }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            Section {
                ForEach(model.profiles) { profile in
                    ProfileRow(profile: profile, delete: { deleting = profile })
                }
            } footer: {
                Text("Switching to a profile sets the section of every app it remembers. Apps it doesn't know keep theirs.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Switch with a Focus") {
                    Button("Open Focus Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            } footer: {
                Text("In a Focus, choose Add Filter › Cubby and pick a profile. Cubby switches to it while the Focus is on, and back when it ends.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Add Profile") { model.addProfile() }
                    .help("Save how your apps are sorted now as a new profile")
                if let current = model.currentProfile {
                    Button("Update “\(current.name)” With Current Sections") { model.updateCurrentProfile() }
                        .help("Replace this profile's sections with how your apps are sorted now")
                }
            }
            .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            )) {
                Button("Delete", role: .destructive) {
                    if let deleting { model.deleteProfile(deleting.id) }
                    deleting = nil
                }
            } message: {
                Text("Your apps keep their current sections.")
            }
        }
    }
}

private struct ProfileRow: View {
    @Environment(AppModel.self) private var model
    let profile: Profile
    let delete: () -> Void

    var body: some View {
        HStack(spacing: Space.sm) {
            TextField("Name", text: Binding(
                get: { profile.name },
                set: { model.renameProfile(profile.id, to: $0) }
            ))
            .labelsHidden()
            .textFieldStyle(.plain)
            .accessibilityLabel("Profile name")
            Spacer()
            if model.currentProfile?.id == profile.id {
                Label("Current", systemImage: "checkmark")
                    .foregroundStyle(.secondary)
            } else {
                Button("Switch") { Task { await model.switchToProfile(profile.id) } }
                    .help("Use this profile's sections now")
            }
            Button(action: delete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete this profile")
            .accessibilityLabel("Delete \(profile.name)")
        }
    }
}
