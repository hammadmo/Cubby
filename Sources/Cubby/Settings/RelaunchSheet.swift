import SwiftUI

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
