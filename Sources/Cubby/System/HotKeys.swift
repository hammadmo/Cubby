import Carbon.HIToolbox
import CubbyKit

/// Global shortcuts through Carbon's RegisterEventHotKey: no permission
/// needed, and they work while another app is in full screen.
final class HotKeys {
    enum Action: UInt32, CaseIterable {
        case toggleHidden = 1
        case openBar = 2
    }

    static let shared = HotKeys()
    /// Called on the main thread when a registered shortcut is pressed.
    var onPress: ((Action) -> Void)?
    private var refs: [Action: EventHotKeyRef] = [:]
    private var handlerInstalled = false

    private init() {}

    /// Registers `shortcut` for `action`, replacing what was there. nil clears it.
    /// Returns false when macOS refuses the shortcut.
    @discardableResult
    func set(_ shortcut: Shortcut?, for action: Action) -> Bool {
        installHandler()
        if let ref = refs.removeValue(forKey: action) { UnregisterEventHotKey(ref) }
        guard let shortcut else { return true }
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4342_4259), id: action.rawValue)  // "CBBY"
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            log.notice("hotkey \(shortcut.displayName, privacy: .public) refused: \(status)")
            return false
        }
        refs[action] = ref
        return true
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let raw = id.id
            MainActor.assumeIsolated {
                if let action = HotKeys.Action(rawValue: raw) { HotKeys.shared.onPress?(action) }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
