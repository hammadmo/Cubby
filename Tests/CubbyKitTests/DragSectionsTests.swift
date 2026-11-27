import Testing
@testable import CubbyKit

private let me = "com.idrmido.cubby"
private func icon(_ bundle: String, _ x: Double) -> MenuBarIcon {
    MenuBarIcon(bundleID: bundle, appName: bundle, pid: 1, x: x)
}

@Test func sidesSplitAtTheChevron() {
    let icons = [icon("a", 100), icon("b", 900), icon(me, 500), icon("c", 300), icon("c", 700)]
    let sides = DragSections.sides(of: icons, chevronX: 500, me: me)
    #expect(sides == ["a": .left, "b": .right, "c": .right])
}

@Test func onlyAChangeOfSideCountsAsADrag() {
    let rules = [
        "a": AppRule(bundleID: "a", name: "A", section: .shown),
        "b": AppRule(bundleID: "b", name: "B", section: .hidden),
        "c": AppRule(bundleID: "c", name: "C", section: .shown),
    ]
    let old: [String: IconSide] = ["a": .right, "b": .left, "c": .left]
    let new: [String: IconSide] = ["a": .left, "b": .right, "c": .left, "d": .left]
    let moves = DragSections.moves(from: old, to: new, visible: ["a", "b", "c", "d"], rules: rules)
    // a dragged left → Hidden; b dragged right → Shown; c didn't move (stays Shown though left);
    // d was never seen before, so its first side is only recorded.
    #expect(moves == ["a": .hidden, "b": .shown])
}

@Test func hiddenIconsDontCount() {
    let rules = ["b": AppRule(bundleID: "b", name: "B", section: .alwaysHidden)]
    let moves = DragSections.moves(from: ["b": .left], to: ["b": .right], visible: [], rules: rules)
    #expect(moves.isEmpty)
}

@Test func draggingAnAlwaysHiddenAppLeftKeepsIt() {
    let rules = ["b": AppRule(bundleID: "b", name: "B", section: .alwaysHidden)]
    let moves = DragSections.moves(from: ["b": .right], to: ["b": .left], visible: ["b"], rules: rules)
    #expect(moves.isEmpty)
}
