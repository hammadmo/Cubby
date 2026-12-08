import AppKit
import CubbyKit

/// Self-test checks for M3 and M4: the Cubby bar, shortcuts, the bar from the keyboard, search (S-030, S-031).
extension SelfTest {
    static func runBar(model: AppModel, fake: FakeVisibility, bar: CubbyBar?) async {
        let me = model.me
        model.useSampleApps(SeedData.icons, rules: SeedData.rules)
        await model.refresh()
        await model.setMode(.hiding)

        // S-015
        let apps = model.barApps
        check("S-015 the bar lists running Hidden apps", Set(apps.hidden.compactMap(\.bundleID))
              == ["com.example.stats", "com.example.clipboard", "com.example.longname"])
        check("S-015 then running Always Hidden apps, not quit ones", apps.alwaysHidden.compactMap(\.bundleID) == ["com.example.drive"])
        if let bar {
            await bar.show().value
            let panel = bar.nsWindow as? NSPanel
            check("S-015 the bar is a non-activating panel above the menu bar",
                  panel?.styleMask.contains(.nonactivatingPanel) == true && panel?.level.rawValue == NSWindow.Level.mainMenu.rawValue + 1)
            check("S-015 it joins all Spaces", panel?.collectionBehavior.contains(.canJoinAllSpaces) == true)
            // S-018
            panel?.cancelOperation(nil)
            check("S-018 Escape closes the bar", !bar.isOpen, "query='\(bar.selection.query)'")
        }

        // S-016
        model.setChevronOpensBar(true)
        check("S-016 the click setting is saved", CubbyState.load(from: Store.url).chevronOpensBar == true)
        let before = fake.log.count
        bar?.toggle()
        check("S-016 opening the bar leaves the list alone", fake.log.count == before)
        bar?.close()
        model.setChevronOpensBar(false)

        // S-017
        var presses: [[String]] = []
        var results: [IconPress] = [.behindNotch, .pressed]
        model.env.iconPositions = { _ in [("Stats CPU", 300)] }
        model.env.pressIcon = { _, _, _, _ in
            presses.append(fake.lastActivated ?? [])
            return results.isEmpty ? .pressed : results.removeFirst()
        }
        model.env.isMenuBarBusy = { false }
        model.hideAgainUnit = .milliseconds(20)
        if let stats = model.apps.first(where: { $0.bundleID == "com.example.stats" }) {
            await model.openApp(stats)
        }
        check("S-017 first the app joins the current list", presses.first?.contains("com.example.stats") == true
              && presses.first?.contains("com.example.weather") == true)
        check("S-017 under the notch, only Cubby and the app", presses.dropFirst().first == [me, "com.example.stats"])
        check("S-017 afterwards the app hides again", fake.lastActivated?.contains("com.example.stats") == false && fake.live == 1)

        // S-019
        if let clip = model.apps.first(where: { $0.bundleID == "com.example.clipboard" }) {
            await model.setSection(.shown, for: clip)
        }
        check("S-019 a section changed from the bar leaves the bar", !model.barApps.hidden.contains { $0.bundleID == "com.example.clipboard" })
    }

    static func runKeyboard(model: AppModel, bar: CubbyBar?, fake: FakeVisibility) async {
        // S-020
        var accepts = true
        var registered: [HotKeys.Action: Shortcut?] = [:]
        model.env.registerShortcut = { shortcut, action in
            guard accepts else { return false }
            registered[action] = shortcut
            return true
        }
        let optionB = Shortcut(keyCode: 11, modifiers: Shortcut.option | Shortcut.command)
        model.setShortcut(Shortcut(keyCode: 11, modifiers: 0), for: .toggleHidden)
        check("S-020 a shortcut without ⌘ ⌥ ⌃ is refused", model.shortcutErrors[.toggleHidden] != nil && model.state.toggleShortcut == nil)
        model.setShortcut(optionB, for: .toggleHidden)
        check("S-020 a good shortcut is registered and saved", registered[.toggleHidden] == optionB
              && CubbyState.load(from: Store.url).toggleShortcut == optionB && model.shortcutErrors[.toggleHidden] == nil)
        model.setShortcut(optionB, for: .openBar)
        check("S-020 the same shortcut can't do both", model.shortcutErrors[.openBar] != nil && model.state.barShortcut == nil)
        accepts = false
        model.setShortcut(Shortcut(keyCode: 12, modifiers: Shortcut.control), for: .toggleHidden)
        check("S-020 when registering fails, it says so and keeps the old one",
              model.shortcutErrors[.toggleHidden] == "Unable to use this shortcut. Try another." && model.state.toggleShortcut == optionB)
        accepts = true
        model.setShortcut(nil, for: .toggleHidden)
        check("S-020 Delete clears the shortcut", model.state.toggleShortcut == nil)
        let probe = Shortcut(keyCode: 80, modifiers: Shortcut.control | Shortcut.option | Shortcut.shift | Shortcut.command)
        check("S-020 Carbon registers a real global shortcut", HotKeys.shared.set(probe, for: .openBar))
        HotKeys.shared.set(nil, for: .openBar)

        // S-021 and S-022
        guard let bar, let panel = bar.nsWindow as? BarPanel ?? { bar.show(); return bar.nsWindow as? BarPanel }() else {
            check("S-021 the bar exists", false)
            return
        }
        bar.close()
        await bar.show(selectFirst: true).value
        let ordered = bar.orderedApps.compactMap(\.bundleID)
        check("S-021 the shortcut opens the bar with the first app selected", bar.selection.bundle == ordered.first && bar.isOpen)
        func press(_ code: UInt16, _ characters: String = "") {
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: panel.windowNumber, context: nil, characters: characters,
                                            charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) {
                panel.keyDown(with: event)
            }
        }
        press(124)
        check("S-022 → selects the next app", ordered.count < 2 || bar.selection.bundle == ordered[1])
        press(123)
        press(123)
        check("S-022 ← stops at the first app", bar.selection.bundle == ordered.first)
        var opened: String?
        model.env.pressIcon = { bundle, _, _, _ in opened = bundle; return .pressed }
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        check("S-022 Return opens the selected app and closes the bar", opened == ordered.first && !bar.isOpen)

        // S-030 (S-019 moved Clipboard History to Shown; put it back in the bar)
        if let clip = model.apps.first(where: { $0.bundleID == "com.example.clipboard" }) {
            await model.setSection(.hidden, for: clip)
        }
        await bar.show(selectFirst: true).value
        press(8, "c")
        press(37, "l")
        check("S-030 typing narrows the bar to matches, best first",
              bar.visibleApps.compactMap(\.bundleID) == ["com.example.clipboard", "com.example.drive"]
              && bar.selection.bundle == "com.example.clipboard",
              "\(bar.visibleApps.compactMap(\.bundleID)) selected \(bar.selection.bundle ?? "-")")
        press(51)
        check("S-030 ⌫ edits the text", bar.selection.query == "c")
        press(7, "x")
        press(16, "y")
        check("S-030 no match leaves the bar empty", bar.visibleApps.isEmpty)
        press(53)
        check("S-030 Escape clears the text first", bar.selection.query.isEmpty && bar.isOpen)
        press(53)
        check("S-030 a second Escape closes the bar", !bar.isOpen)
        await bar.show(selectFirst: true).value
        // A one-icon app: an app with several icons opens a "which icon?" menu that waits for a click.
        for (code, letter) in [(37, "l"), (31, "o"), (45, "n")] { press(UInt16(code), letter) }
        opened = nil
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        check("S-030 Return opens the first match", opened == "com.example.longname" && !bar.isOpen,
              "opened \(opened ?? "-") open=\(bar.isOpen) visible \(bar.visibleApps.compactMap(\.bundleID))")

        // S-031
        await bar.show(selectFirst: true).value
        press(6, "w")
        press(14, "e")
        check("S-031 search finds Shown apps too", bar.visibleApps.compactMap(\.bundleID) == ["com.example.weather"],
              "\(bar.visibleApps.compactMap(\.bundleID))")
        bar.handle(.escape)
        press(1, "s")
        // Equal matches keep their input order (unit-tested), so Shown apps must come last in the input.
        let candidates = model.searchableApps.compactMap(\.bundleID)
        let shownStart = candidates.firstIndex { model.state.section(of: $0) == .shown } ?? candidates.count
        check("S-031 Shown apps come after hidden ones in the same rank",
              candidates[shownStart...].allSatisfy { model.state.section(of: $0) == .shown } && shownStart > 0, "\(candidates)")
        bar.handle(.escape)
        press(6, "w")
        press(14, "e")
        let activationsBefore = fake.log.count
        var waited: Bool?
        model.env.pressIcon = { bundle, _, _, wait in opened = bundle; waited = wait; return .pressed }
        press(36)
        try? await Task.sleep(for: .milliseconds(300))
        let newActivations = fake.log.dropFirst(activationsBefore).filter { $0 == "activate" }.count
        check("S-031 opening a Shown app presses it in place, with no lift",
              opened == "com.example.weather" && waited == false && newActivations == 0,
              "opened \(opened ?? "-") waited \(String(describing: waited)) activations \(newActivations)")
    }
}
