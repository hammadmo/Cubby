import Foundation

/// Which side of the chevron an app's icons sit on.
public enum IconSide: String, Codable, Sendable {
    case left, right
}

/// Drag-to-section: ⌘-drag an app's icon past the chevron to move it between
/// Shown (right of the chevron) and Hidden (left). Cubby compares each app's
/// side with the side it last saw, and only a change counts as a drag, so a
/// section picked in Settings is never overridden by where the icon happens to sit.
public enum DragSections {
    /// Each app's side now. An app with several icons is right of the chevron
    /// if any of its icons is (the most visible wins, as macOS hides per app).
    public static func sides(of icons: [MenuBarIcon], chevronX: Double, me: String) -> [String: IconSide] {
        var result: [String: IconSide] = [:]
        for icon in icons {
            guard let bundle = icon.bundleID, bundle != me, let x = icon.x else { continue }
            let side: IconSide = x > chevronX ? .right : .left
            if result[bundle] != .right { result[bundle] = side }
        }
        return result
    }

    /// The section changes the user made by dragging: apps that are visible
    /// now and sit on another side than last time.
    public static func moves(from old: [String: IconSide], to new: [String: IconSide],
                             visible: Set<String>, rules: [String: AppRule]) -> [String: MenuSection] {
        var result: [String: MenuSection] = [:]
        for (bundle, side) in new where visible.contains(bundle) {
            guard let before = old[bundle], before != side else { continue }
            let current = rules[bundle]?.section
            switch side {
            case .right where current != .shown: result[bundle] = .shown
            case .left where current == .shown: result[bundle] = .hidden
            default: break
            }
        }
        return result
    }
}
