import AppKit
import CubbyKit
import SwiftUI

/// Click, then type a shortcut. Escape cancels; Delete clears.
struct ShortcutRecorder: View {
    @Environment(AppModel.self) private var model
    let title: String
    let action: HotKeys.Action
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        LabeledContent {
            HStack(spacing: Space.xs) {
                Button(buttonTitle) { recording ? stop() : start() }
                    .help(recording ? "Type a shortcut. Escape cancels, Delete clears." : "Click to record a shortcut")
                if model.shortcut(for: action) != nil && !recording {
                    Button {
                        model.setShortcut(nil, for: action)
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear this shortcut")
                    .accessibilityLabel("Clear \(title) shortcut")
                }
            }
        } label: {
            Text(title)
            if let error = model.shortcutErrors[action] {
                Text(error).foregroundStyle(.red)
            }
        }
        .onDisappear { stop() }
    }

    private var buttonTitle: String {
        if recording { return "Type Shortcut…" }
        return model.shortcut(for: action)?.displayName ?? "Record Shortcut"
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { handle(event) }
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 && flags.isEmpty { stop(); return }  // Escape
        if (event.keyCode == 51 || event.keyCode == 117) && flags.isEmpty {  // Delete
            model.setShortcut(nil, for: action)
            stop()
            return
        }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= Shortcut.command }
        if flags.contains(.option) { modifiers |= Shortcut.option }
        if flags.contains(.control) { modifiers |= Shortcut.control }
        if flags.contains(.shift) { modifiers |= Shortcut.shift }
        model.setShortcut(Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers), for: action)
        stop()
    }
}
