import ServiceManagement

/// Open at login, through SMAppService (macOS 13+). macOS may ask the user to
/// approve it in System Settings › General › Login Items.
enum LoginItem {
    enum State: Equatable { case on, off, needsApproval }

    static var state: State {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        default: .off
        }
    }

    /// Returns the state after the change, or nil when macOS refused it.
    static func set(_ on: Bool) -> State? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return state
        } catch {
            log.error("open at login: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
