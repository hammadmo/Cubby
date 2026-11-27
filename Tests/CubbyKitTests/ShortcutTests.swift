import Foundation
import Testing
@testable import CubbyKit

@Test func namesFollowApplesModifierOrder() {
    let shortcut = Shortcut(keyCode: 49, modifiers: Shortcut.command | Shortcut.control | Shortcut.option | Shortcut.shift)
    #expect(shortcut.displayName == "⌃⌥⇧⌘Space")
    #expect(Shortcut(keyCode: 11, modifiers: Shortcut.option).displayName == "⌥B")
}

@Test func plainKeysNeedAModifierButFunctionKeysDont() {
    #expect(!Shortcut(keyCode: 11, modifiers: 0).isValid)
    #expect(!Shortcut(keyCode: 11, modifiers: Shortcut.shift).isValid)
    #expect(Shortcut(keyCode: 11, modifiers: Shortcut.control).isValid)
    #expect(Shortcut(keyCode: 111, modifiers: 0).isValid)
}

@Test func shortcutsAreSaved() throws {
    var state = CubbyState()
    state.toggleShortcut = Shortcut(keyCode: 11, modifiers: Shortcut.option | Shortcut.command)
    let data = try JSONEncoder().encode(state)
    let loaded = try JSONDecoder().decode(CubbyState.self, from: data)
    #expect(loaded.toggleShortcut == state.toggleShortcut)
    #expect(loaded.barShortcut == nil)
}
