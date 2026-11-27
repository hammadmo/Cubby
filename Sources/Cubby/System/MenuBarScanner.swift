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
