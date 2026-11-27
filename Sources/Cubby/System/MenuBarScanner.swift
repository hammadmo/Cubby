import AppKit
import ApplicationServices
import CubbyKit

/// Reads every app's menu bar icons through Accessibility (AXExtrasMenuBar).
/// Runs off the main thread: one slow app can take its full AX timeout.
enum MenuBarScanner {
    static var hasAccess: Bool { AXIsProcessTrusted() }

    /// Makes macOS list Cubby under Privacy & Security › Accessibility, so the
    /// user only has to turn it on. An AX query from an untrusted app does that.
    static func registerForAccess() {
        let system = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute as CFString, &value)
    }

    struct RunningApp: Sendable {
        var pid: pid_t
        var bundleID: String?
        var name: String
        var path: String?
    }

    static func scan() async -> [MenuBarIcon] {
        let apps = NSWorkspace.shared.runningApplications.map {
            RunningApp(pid: $0.processIdentifier, bundleID: $0.bundleIdentifier,
                       name: $0.localizedName ?? $0.bundleIdentifier ?? "Unknown App", path: $0.bundleURL?.path)
        }
        return await Task.detached(priority: .userInitiated) { icons(of: apps) }.value
    }

    nonisolated private static func icons(of apps: [RunningApp]) -> [MenuBarIcon] {
        // The default for every element, including children: one hung app costs at most 0.25 s per call.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
        var result: [MenuBarIcon] = []
        for app in apps {
            let element = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(element, 0.25)
            var bar: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, "AXExtrasMenuBar" as CFString, &bar) == .success,
                  let bar, CFGetTypeID(bar) == AXUIElementGetTypeID() else { continue }
            var children: CFTypeRef?
            guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
                  let list = children as? [AXUIElement] else { continue }
            for child in list {
                var x: Double?
                var position: CFTypeRef?
                if AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &position) == .success,
                   let position, CFGetTypeID(position) == AXValueGetTypeID() {
                    var point = CGPoint.zero
                    if AXValueGetValue(position as! AXValue, .cgPoint, &point) { x = point.x }
                }
                result.append(MenuBarIcon(bundleID: app.bundleID, appName: app.name, pid: app.pid, appPath: app.path, x: x))
            }
        }
        return result
    }
}

/// Opening a hidden app's real menu from the Cubby bar.
enum IconPress: Sendable, Equatable {
    case pressed
    /// The icon came back, but under the notch where it can't open a menu.
    case behindNotch
    case notFound
}

extension MenuBarScanner {
    /// The label and left edge of each of an app's icons. Positions of hidden
    /// icons are stale; the press compares against them to see the icon move.
    static func icons(ofBundle bundle: String) async -> [(label: String, x: Double)] {
        guard let pid = pid(of: bundle) else { return [] }
        return await Task.detached(priority: .userInitiated) {
            children(of: pid).enumerated().map { index, child in
                (label(of: child) ?? "Icon \(index + 1)", position(of: child) ?? -1)
            }
        }.value
    }

    /// Waits for the icon to move off `staleX` (when it was hidden), checks that
    /// it isn't under the notch, then presses it. AXPress on a menu blocks until
    /// the menu closes; with a short timeout it returns -25204, which counts as pressed.
    static func press(bundle: String, index: Int, staleX: Double?, waitForMove: Bool) async -> IconPress {
        guard let pid = pid(of: bundle) else { return .notFound }
        let notchRight = Double(NSScreen.main?.auxiliaryTopRightArea?.minX ?? 0)
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return await Task.detached(priority: .userInitiated) {
            // Icons left of this are under the notch or behind the front app's menus.
            let limit = max(notchRight, frontPID.map(appMenusRightEdge) ?? 0)
            AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
            var element: AXUIElement?
            var x: Double?
            for _ in 0..<12 {
                let list = children(of: pid)
                if index < list.count {
                    element = list[index]
                    x = position(of: list[index])
                    if !waitForMove || x != staleX { break }
                }
                usleep(50_000)  // a blocking wait on this background task
            }
            guard let element, let x else { return .notFound }
            if x < limit { return .behindNotch }
            let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
            return result == .success || result == .cannotComplete ? .pressed : .notFound
        }.value
    }

    /// The title and description of each of an app's icons, for Show When It Changes.
    static func texts(ofBundle bundle: String) async -> [String] {
        guard let pid = pid(of: bundle) else { return [] }
        return await Task.detached(priority: .utility) {
            children(of: pid).map { child in
                [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { attribute -> String? in
                    var value: CFTypeRef?
                    guard AXUIElementCopyAttributeValue(child, attribute as CFString, &value) == .success else { return nil }
                    return value as? String
                }.joined(separator: " | ")
            }
        }.value
    }

    private static func pid(of bundle: String) -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.processIdentifier
    }

    nonisolated private static func children(of pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success,
              let bar, CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success else { return [] }
        return children as? [AXUIElement] ?? []
    }

    /// Where the front app's menus end, for Show when hovering.
    static func frontMenusRightEdge() async -> Double? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        let edge = await Task.detached(priority: .utility) { appMenusRightEdge(pid) }.value
        return edge > 0 ? edge : nil
    }

    /// The right edge of the front app's menus (File, Edit, …) in the menu bar.
    nonisolated private static func appMenusRightEdge(_ pid: pid_t) -> Double {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var bar: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &bar) == .success,
              let bar, CFGetTypeID(bar) == AXUIElementGetTypeID() else { return 0 }
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
              let menus = children as? [AXUIElement] else { return 0 }
        return menus.compactMap { menu -> Double? in
            guard let x = position(of: menu) else { return nil }
            var value: CFTypeRef?
            var size = CGSize.zero
            if AXUIElementCopyAttributeValue(menu, kAXSizeAttribute as CFString, &value) == .success, let value,
               CFGetTypeID(value) == AXValueGetTypeID() { AXValueGetValue(value as! AXValue, .cgSize, &size) }
            return x + size.width
        }.max() ?? 0
    }

    nonisolated private static func position(of element: AXUIElement) -> Double? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point.x : nil
    }

    nonisolated private static func label(of element: AXUIElement) -> String? {
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
               let text = value as? String, !text.isEmpty { return text }
        }
        return nil
    }
}
