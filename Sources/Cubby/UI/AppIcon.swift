import AppKit
import SwiftUI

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
