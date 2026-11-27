import AppKit
import CoreGraphics

/// Whether the user is using the menu bar right now, so Hide again after waits.
/// Reads only window positions and owners, which need no Screen Recording.
enum MenuBarActivity {
    /// The owners of windows that always touch the top of the screen.
    private static let alwaysThere: Set<String> = ["Window Server", "Dock"]

    static func isBusy() -> Bool {
        pointerInMenuBar() || menuOrPopoverOpen()
    }

    static func pointerInMenuBar() -> Bool {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else { return false }
        let barHeight = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
        return mouse.y >= screen.frame.maxY - barHeight
    }

    /// A pop-up menu anywhere, or another app's window touching the menu bar
    /// (a menu bar app's popover or panel).
    static func menuOrPopoverOpen() -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let me = getpid()
        let popUpMenu = Int(CGWindowLevelForKey(.popUpMenuWindow))
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? Int32, pid != me,
                  let layer = window[kCGWindowLayer as String] as? Int, layer > 0 else { continue }
            if layer == popUpMenu { return true }
            let owner = window[kCGWindowOwnerName as String] as? String ?? ""
            guard !alwaysThere.contains(owner),
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let y = bounds["Y"] as? Double else { continue }
            if y <= 40 { return true }
        }
        return false
    }
}
