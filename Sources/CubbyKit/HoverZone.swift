import CoreGraphics

/// Show when hovering: where on the screen a resting pointer brings hidden
/// apps back. That's the menu bar strip, right of the front app's menus
/// (File, Edit, …), so using those menus never shows apps by accident.
public enum HoverZone {
    /// `point` and `screen` are in Cocoa coordinates (origin bottom-left).
    /// `menusRightEdge` is an x in the same space, or nil when unknown.
    public static func contains(_ point: CGPoint, screen: CGRect, barHeight: CGFloat, menusRightEdge: CGFloat?) -> Bool {
        guard screen.contains(point) || point.y == screen.maxY, point.x >= screen.minX, point.x <= screen.maxX else { return false }
        guard point.y >= screen.maxY - max(barHeight, 24) else { return false }
        return point.x > (menusRightEdge ?? screen.minX)
    }

    /// How long the pointer must rest before apps come back, so a quick pass
    /// across the menu bar doesn't flash them.
    public static let restDelay = 0.4
}
