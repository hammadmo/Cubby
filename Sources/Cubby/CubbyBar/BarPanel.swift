import AppKit
import Observation

// The Cubby bar's panel and key routing: which keys it takes (BarKey), the
// selection and search text the view shows (BarSelection), and the
// non-activating panel itself (BarPanel). CubbyBar.handle(_:) acts on the keys.

enum BarKey: Equatable {
    case left, right, open, deleteBackward, escape
    case type(String)
}

@Observable
final class BarSelection {
    var bundle: String?
    /// What the user typed to search the bar; empty shows every app.
    var query = ""
}

/// A non-activating panel that can still take keys: Escape, ← →, Return.
final class BarPanel: NSPanel {
    var onEscape: (() -> Void)?
    var onKey: ((BarKey) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    /// Whether the user is typing a search (Space then types a space instead of opening).
    var isSearching: () -> Bool = { false }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .control, .option])
        let key: BarKey? = switch event.keyCode {
        case 123: .left
        case 124: .right
        case 36, 76: .open  // Return, Enter
        case 49: isSearching() ? .type(" ") : .open  // Space
        case 51: .deleteBackward
        case 53: .escape
        default:
            if flags.isEmpty, let text = event.characters, !text.isEmpty,
               text.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.value < 0xF700 }) {
                .type(text)
            } else {
                nil
            }
        }
        if let key, onKey?(key) == true { return }
        super.keyDown(with: event)
    }
}
