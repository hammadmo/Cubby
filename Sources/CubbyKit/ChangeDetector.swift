import Foundation

/// Show When It Changes: notices when a hidden app's icon text (title or
/// description) changes. The first look only sets a baseline, and after a
/// change the app gets a cooldown, so an icon that updates every second
/// (a CPU meter) shows at most once a minute.
public struct ChangeDetector: Sendable {
    public var cooldown: TimeInterval
    private var baseline: [String: [String]] = [:]
    private var quietUntil: [String: Date] = [:]

    public init(cooldown: TimeInterval = 60) {
        self.cooldown = cooldown
    }

    /// Records the app's icon texts now. Returns true when the app should be shown.
    public mutating func observe(_ bundle: String, texts: [String], now: Date) -> Bool {
        defer { baseline[bundle] = texts }
        guard let before = baseline[bundle], before != texts else { return false }
        if let quiet = quietUntil[bundle], now < quiet { return false }
        quietUntil[bundle] = now.addingTimeInterval(cooldown)
        return true
    }

    /// Forgets an app (it quit, or the option was turned off).
    public mutating func forget(_ bundle: String) {
        baseline[bundle] = nil
        quietUntil[bundle] = nil
    }
}
