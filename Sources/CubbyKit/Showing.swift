import Foundation

/// Why hidden apps are showing. It decides what brings them back down:
/// "Hide again after" for a click, leaving the menu bar for hover, the
/// microphone and camera turning off for a capture.
public enum ShowReason: Sendable, Equatable {
    case click, optionClick, shortcut, hover, capture, launch
}

/// Something that can show or hide hidden apps.
public enum ShowEvent: Sendable, Equatable {
    /// A chevron click. `opensBar` is the "Clicking the chevron" setting.
    case click(optionKey: Bool, opensBar: Bool)
    /// The "Show or hide hidden apps" shortcut.
    case shortcut
    /// The pointer rested on the menu bar long enough. `enabled` is the hover setting.
    case hoverRested(enabled: Bool)
    /// The pointer left the menu bar.
    case pointerLeft
    /// A microphone or camera turned on. `somethingHidden`: Cubby is holding a list.
    case captureStarted(enabled: Bool, somethingHidden: Bool)
    /// Every microphone and camera is off again.
    case captureEnded
    /// Cubby launched with the mode it had last time.
    case launched
    /// "Hide again after" ran out while the menu bar was free.
    case hideAgainExpired
}

/// What to do with the "Hide again after" timer.
public enum HideAgainTimer: Sendable, Equatable {
    case start, stop, keep
}

/// What the app should do after an event.
public struct ShowingPlan: Sendable, Equatable {
    /// The new mode, or nil to leave it as it is.
    public var mode: BarMode?
    public var timer: HideAgainTimer
    /// Open (or close) the Cubby bar instead of changing the mode.
    public var openBar: Bool

    public init(mode: BarMode? = nil, timer: HideAgainTimer = .keep, openBar: Bool = false) {
        self.mode = mode
        self.timer = timer
        self.openBar = openBar
    }

    public static let nothing = ShowingPlan()
}

/// Every rule for showing hidden apps and bringing them back down, in one place.
/// Every way into "showing" has a way back that works with every setting
/// (fix log, 2026-11-28 and 2026-11-29).
public struct Showing: Sendable, Equatable {
    /// Why apps are showing now, or nil when they're hidden (or nobody knows why).
    public private(set) var reason: ShowReason?

    public init() {}

    /// Apps were hidden some other way (a direct mode change): no reason any more.
    public mutating func forget() {
        reason = nil
    }

    public mutating func handle(_ event: ShowEvent, mode: BarMode, hideAgainAfter: Int) -> ShowingPlan {
        let timer: HideAgainTimer = hideAgainAfter > 0 ? .start : .stop
        switch event {
        case .click(optionKey: true, _):
            return show(.showingAll, because: .optionClick, timer: timer)
        case .click(optionKey: false, opensBar: true) where mode == .hiding:
            return ShowingPlan(openBar: true)
        case .click(optionKey: false, _):
            return mode == .hiding ? show(.showing, because: .click, timer: timer) : hide()
        case .shortcut:
            return mode == .hiding ? show(.showing, because: .shortcut, timer: timer) : hide()
        case .hoverRested(let enabled):
            guard enabled, mode == .hiding else { return .nothing }
            // The timer waits until the pointer leaves.
            return show(.showing, because: .hover, timer: .stop)
        case .pointerLeft:
            guard reason == .hover, mode != .hiding else { return .nothing }
            reason = nil
            return ShowingPlan(timer: timer)
        case .captureStarted(let enabled, let somethingHidden):
            guard enabled, somethingHidden, mode != .showingAll else { return .nothing }
            // Stays until the capture ends; no timer.
            return show(.showingAll, because: .capture, timer: .stop)
        case .captureEnded:
            guard reason == .capture else { return .nothing }
            reason = nil
            return mode == .showingAll ? ShowingPlan(mode: .hiding, timer: .stop) : .nothing
        case .launched:
            guard mode != .hiding else { return .nothing }
            reason = .launch
            return ShowingPlan(timer: timer)
        case .hideAgainExpired:
            return mode == .hiding ? .nothing : hide()
        }
    }

    private mutating func show(_ mode: BarMode, because why: ShowReason, timer: HideAgainTimer) -> ShowingPlan {
        reason = why
        return ShowingPlan(mode: mode, timer: timer)
    }

    private mutating func hide() -> ShowingPlan {
        reason = nil
        return ShowingPlan(mode: .hiding, timer: .stop)
    }
}
