import CoreGraphics
import Testing
@testable import CubbyKit

private let screen = CGRect(x: 0, y: 0, width: 1680, height: 1050)

@Test func theMenuBarRightOfTheAppMenusCounts() {
    #expect(HoverZone.contains(CGPoint(x: 1200, y: 1040), screen: screen, barHeight: 30, menusRightEdge: 600))
    #expect(HoverZone.contains(CGPoint(x: 1200, y: 1050), screen: screen, barHeight: 30, menusRightEdge: 600))
}

@Test func theAppMenusDontCount() {
    #expect(!HoverZone.contains(CGPoint(x: 300, y: 1040), screen: screen, barHeight: 30, menusRightEdge: 600))
}

@Test func belowTheMenuBarDoesntCount() {
    #expect(!HoverZone.contains(CGPoint(x: 1200, y: 1000), screen: screen, barHeight: 30, menusRightEdge: 600))
}

@Test func hoverIsOffUntilTurnedOn() {
    #expect(CubbyState().showOnHover == false)
}
