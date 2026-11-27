import AppKit
import CubbyKit
import SwiftUI

/// "Allow Accessibility": a small window, because the user switches to
/// System Settings and back. It closes by itself once permission arrives.
final class PermissionWindow {
    private var window: NSWindow?
    private var timer: Timer?
    private let model: AppModel
    private let granted: () -> Void

    init(model: AppModel, granted: @escaping () -> Void) {
        self.model = model
        self.granted = granted
    }

    var nsWindow: NSWindow? { window }

    func show() {
        if window == nil {
            let state = PermissionState()
            let view = PermissionView(state: state).themed()
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Allow Accessibility"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        startWatching()
    }

    func close() {
        timer?.invalidate()
        timer = nil
        window?.close()
    }

    /// Checks once a second while the window is open; closes within 2 seconds of the grant.
    private func startWatching() {
        guard timer == nil, !Store.isOverridden else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if MenuBarScanner.hasAccess {
                    self.close()
                    self.granted()
                } else if self.window?.isVisible != true {
                    self.timer?.invalidate()
                    self.timer = nil
                }
            }
        }
    }
}

@Observable
final class PermissionState {
    var waiting = false
}

struct PermissionView: View {
    let state: PermissionState

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Label {
                Text("Allow Accessibility").font(.title2.bold())
            } icon: {
                Image(systemName: "accessibility").foregroundStyle(.tint)
            }
            Text("Cubby reads which apps have menu bar icons and opens their menus. It never moves your pointer or records your screen.")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.sm) {
                if state.waiting {
                    ProgressView().controlSize(.small)
                    Text("Waiting for permission…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Accessibility Settings") {
                    state.waiting = true
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.lg)
        .frame(width: 420)
        .noInitialFocus()
    }
}

/// Cubby only works from an Applications folder: macOS ignores the
/// allow-list for apps anywhere else.
enum FolderCheck {
    static func makeAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Cubby Must Be in Applications"
        alert.informativeText = "macOS only hides icons for apps in an Applications folder. Move Cubby there, then open it again."
        alert.addButton(withTitle: "Show in Finder")
        let quit = alert.addButton(withTitle: "Quit")
        quit.keyEquivalent = "\u{1b}"
        return alert
    }

    /// Returns false (and quits) when Cubby is outside an Applications folder.
    static func passes() -> Bool {
        let path = Bundle.main.bundlePath
        guard !ApplicationsFolder.contains(path, home: NSHomeDirectory()) else { return true }
        NSApp.activate()
        if makeAlert().runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        }
        NSApp.terminate(nil)
        return false
    }
}
