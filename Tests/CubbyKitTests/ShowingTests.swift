import Testing
@testable import CubbyKit

/// One step: the plan, and the reason left behind.
private func run(_ event: ShowEvent, from mode: BarMode, reason start: [ShowEvent] = [], startMode: BarMode = .hiding,
                 hideAgainAfter: Int = 10) -> (ShowingPlan, ShowReason?) {
    var showing = Showing()
    var current = startMode
    for e in start {
        let plan = showing.handle(e, mode: current, hideAgainAfter: hideAgainAfter)
        if let m = plan.mode { current = m }
    }
    let plan = showing.handle(event, mode: mode, hideAgainAfter: hideAgainAfter)
    return (plan, showing.reason)
}

// Clicks and the shortcut

@Test func clickWhileHiddenShowsAndStartsTheTimer() {
    let (plan, reason) = run(.click(optionKey: false, opensBar: false), from: .hiding)
    #expect(plan == ShowingPlan(mode: .showing, timer: .start))
    #expect(reason == .click)
}

@Test func clickWhileShowingHides() {
    #expect(run(.click(optionKey: false, opensBar: false), from: .showing).0 == ShowingPlan(mode: .hiding, timer: .stop))
    #expect(run(.click(optionKey: false, opensBar: false), from: .showingAll).0 == ShowingPlan(mode: .hiding, timer: .stop))
}

@Test func inBarModeAClickWhileHiddenOpensTheBar() {
    #expect(run(.click(optionKey: false, opensBar: true), from: .hiding).0 == ShowingPlan(openBar: true))
}

@Test func inBarModeAClickWhileShowingStillHides() {
    // 2026-11-29: shown apps had no way back in bar mode.
    #expect(run(.click(optionKey: false, opensBar: true), from: .showing).0 == ShowingPlan(mode: .hiding, timer: .stop))
    #expect(run(.click(optionKey: false, opensBar: true), from: .showingAll).0 == ShowingPlan(mode: .hiding, timer: .stop))
}

@Test func optionClickShowsEverythingInEveryMode() {
    for mode in [BarMode.hiding, .showing, .showingAll] {
        for opensBar in [false, true] {
            let (plan, reason) = run(.click(optionKey: true, opensBar: opensBar), from: mode)
            #expect(plan == ShowingPlan(mode: .showingAll, timer: .start))
            #expect(reason == .optionClick)
        }
    }
}

@Test func theShortcutToggles() {
    #expect(run(.shortcut, from: .hiding).0 == ShowingPlan(mode: .showing, timer: .start))
    #expect(run(.shortcut, from: .showing).0 == ShowingPlan(mode: .hiding, timer: .stop))
}

@Test func hideAgainNeverMeansNoTimer() {
    #expect(run(.click(optionKey: false, opensBar: false), from: .hiding, hideAgainAfter: 0).0 == ShowingPlan(mode: .showing, timer: .stop))
}

// Hover

@Test func restingShowsButWaitsForThePointerToLeave() {
    let (plan, reason) = run(.hoverRested(enabled: true), from: .hiding)
    #expect(plan == ShowingPlan(mode: .showing, timer: .stop))
    #expect(reason == .hover)
}

@Test func hoverOffOrAlreadyShowingDoesNothing() {
    #expect(run(.hoverRested(enabled: false), from: .hiding).0 == .nothing)
    #expect(run(.hoverRested(enabled: true), from: .showing).0 == .nothing)
}

@Test func leavingAfterHoverStartsTheTimer() {
    // 2026-11-28: hover-shown apps never hid.
    let (plan, reason) = run(.pointerLeft, from: .showing, reason: [.hoverRested(enabled: true)])
    #expect(plan == ShowingPlan(timer: .start))
    #expect(reason == nil)
}

@Test func leavingAgainOrAfterAClickDoesNothing() {
    #expect(run(.pointerLeft, from: .showing, reason: [.hoverRested(enabled: true), .pointerLeft], startMode: .hiding).0 == .nothing)
    #expect(run(.pointerLeft, from: .showing, reason: [.click(optionKey: false, opensBar: false)]).0 == .nothing)
}

// Microphone and camera

@Test func captureShowsEverythingWithoutATimer() {
    let (plan, reason) = run(.captureStarted(enabled: true, somethingHidden: true), from: .hiding)
    #expect(plan == ShowingPlan(mode: .showingAll, timer: .stop))
    #expect(reason == .capture)
}

@Test func captureDoesNothingWhenOffNothingHiddenOrAlreadyAll() {
    #expect(run(.captureStarted(enabled: false, somethingHidden: true), from: .hiding).0 == .nothing)
    #expect(run(.captureStarted(enabled: true, somethingHidden: false), from: .showing).0 == .nothing)
    #expect(run(.captureStarted(enabled: true, somethingHidden: true), from: .showingAll).0 == .nothing)
}

@Test func captureEndingHidesWhatCaptureShowed() {
    let (plan, reason) = run(.captureEnded, from: .showingAll, reason: [.captureStarted(enabled: true, somethingHidden: true)])
    #expect(plan == ShowingPlan(mode: .hiding, timer: .stop))
    #expect(reason == nil)
}

@Test func captureEndingLeavesWhatTheUserShowedAlone() {
    // Shown with a click, or hidden and Option-clicked during the call.
    #expect(run(.captureEnded, from: .showing, reason: [.click(optionKey: false, opensBar: false)]).0 == .nothing)
    let afterOptionClick = [ShowEvent.captureStarted(enabled: true, somethingHidden: true),
                            .click(optionKey: false, opensBar: false), .click(optionKey: true, opensBar: false)]
    #expect(run(.captureEnded, from: .showingAll, reason: afterOptionClick).0 == .nothing)
}

@Test func captureEndingAfterTheUserHidAgainDoesNothing() {
    let events = [ShowEvent.captureStarted(enabled: true, somethingHidden: true), .click(optionKey: false, opensBar: false)]
    #expect(run(.captureEnded, from: .hiding, reason: events).0 == .nothing)
}

// Launch and the timer

@Test func launchingWhileShowingStartsTheTimer() {
    // 2026-11-29: apps showing at launch stayed until a click.
    let (plan, reason) = run(.launched, from: .showing)
    #expect(plan == ShowingPlan(timer: .start))
    #expect(reason == .launch)
    #expect(run(.launched, from: .hiding).0 == .nothing)
}

@Test func theTimerHidesWhateverShowedThem() {
    for start in [ShowEvent.click(optionKey: false, opensBar: false), .shortcut, .click(optionKey: true, opensBar: false)] {
        let (plan, reason) = run(.hideAgainExpired, from: .showing, reason: [start])
        #expect(plan == ShowingPlan(mode: .hiding, timer: .stop))
        #expect(reason == nil)
    }
    #expect(run(.hideAgainExpired, from: .hiding).0 == .nothing)
}

@Test func everyWayIntoShowingHasAWayBack() {
    // For each way apps can come up, some event brings them back down
    // whatever the chevron setting is.
    let ways: [(ShowEvent, ShowEvent)] = [
        (.click(optionKey: false, opensBar: false), .hideAgainExpired),
        (.click(optionKey: true, opensBar: true), .hideAgainExpired),
        (.shortcut, .hideAgainExpired),
        (.hoverRested(enabled: true), .pointerLeft),
        (.captureStarted(enabled: true, somethingHidden: true), .captureEnded),
    ]
    for (up, down) in ways {
        for opensBar in [false, true] {
            var showing = Showing()
            var mode = BarMode.hiding
            if let m = showing.handle(up, mode: mode, hideAgainAfter: 10).mode { mode = m }
            #expect(mode != .hiding)
            let plan = showing.handle(down, mode: mode, hideAgainAfter: 10)
            #expect(plan.mode == .hiding || plan.timer == .start)
            // And a click always hides, in bar mode too.
            var again = showing
            #expect(again.handle(.click(optionKey: false, opensBar: opensBar), mode: mode, hideAgainAfter: 10).mode == .hiding)
        }
    }
}
