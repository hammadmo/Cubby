import SwiftUI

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
