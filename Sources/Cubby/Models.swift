import AppKit
import CubbyKit
import os

let log = Logger(subsystem: "com.idrmido.cubby", category: "model")

/// App-wide state: the rules, the apps with icons, and what the menu bar holds.
/// The chevron, Settings, the self-test, and snapshots all go through it.
@Observable
final class AppModel {
    private(set) var state: CubbyState
    /// Every app with a menu bar icon, plus remembered apps that aren't running.
    private(set) var apps: [MenuBarApp] = []
    private(set) var status: HiderStatus = .idle
    var hasAccess: Bool
    /// Sync sections with iCloud (Settings › General); set by AppDelegate.
    @ObservationIgnored var iCloud: ICloudSync?
    /// Icon spacing and the Relaunch Apps sheet (Settings › General).
    let spacing = SpacingSettings()
    /// Open at login (Settings › General).
    let login = LoginSettings()
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .apps {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }
    /// Section changes in Settings › Apps (⌘Z, ⇧⌘Z).
    let undo = UndoManager()

    @ObservationIgnored let hider: Hider
    @ObservationIgnored let me: String
    @ObservationIgnored private let storeURL: URL
    /// Where icons come from: Accessibility, or sample data in tests.
    @ObservationIgnored var scan: () async -> [MenuBarIcon] = { await MenuBarScanner.scan() }
    /// The bundle ids of every running app.
    @ObservationIgnored var running: () -> Set<String> = {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
    /// Told after every change the chevron shows (mode, status, access).
    @ObservationIgnored var onChange: (() -> Void)?
    /// Whether the user is in the menu bar or one of its menus (Hide again after waits).
    @ObservationIgnored var isMenuBarBusy: () -> Bool = { MenuBarActivity.isBusy() }
    /// One "second" of Hide again after; the self-test shortens it.
    @ObservationIgnored var hideAgainUnit: Duration = .seconds(1)
    @ObservationIgnored private var hideAgainTask: Task<Void, Never>?
    /// The rules as last saved, to find which sections changed (iCloud change times).
    @ObservationIgnored private var savedRules: [String: AppRule] = [:]
    /// Told after every save, so Sync sections with iCloud can publish.
    @ObservationIgnored var onSaved: (() -> Void)?
    /// Where Cubby's chevron sits (Accessibility x), from the last scan.
    @ObservationIgnored private(set) var chevronX: Double?
    /// How many icons each app had when last seen (hidden apps report none).
    @ObservationIgnored private var iconCounts: [String: Int] = [:]
    /// The Accessibility side of opening an app from the Cubby bar; the self-test fakes it.
    @ObservationIgnored var iconPositions: (String) async -> [(label: String, x: Double)] = { await MenuBarScanner.icons(ofBundle: $0) }
    @ObservationIgnored var pressIcon: (String, Int, Double?, Bool) async -> IconPress = {
        await MenuBarScanner.press(bundle: $0, index: $1, staleX: $2, waitForMove: $3)
    }
    /// Why the last shortcut couldn't be used, per action (shown under its recorder).
    var shortcutErrors: [HotKeys.Action: String] = [:]
    /// Registers a global shortcut; the self-test can swap it.
    @ObservationIgnored var registerShortcut: (Shortcut?, HotKeys.Action) -> Bool = { HotKeys.shared.set($0, for: $1) }
    /// The app the Cubby bar is opening right now, if any.
    private(set) var pressing: String?

    init(backend: VisibilityBackend, storeURL: URL = Store.url, hasAccess: Bool = MenuBarScanner.hasAccess) {
        self.hider = Hider(backend: backend)
        self.storeURL = storeURL
        let loaded = CubbyState.load(from: storeURL)
        self.state = loaded
        self.hasAccess = hasAccess
        self.me = Bundle.main.bundleIdentifier ?? "com.idrmido.cubby"
        self.savedRules = loaded.rules
    }

    var mode: BarMode { state.mode }

    func apps(in section: MenuSection) -> [MenuBarApp] {
        apps.filter { app in app.bundleID.flatMap { state.section(of: $0) } == section }
    }

    /// Apps macOS can't name: they hide whenever Cubby holds a list.
    var unnamedApps: [MenuBarApp] { apps.filter { $0.bundleID == nil } }

    var hiddenAppCount: Int { state.rules.values.filter { $0.section != .shown }.count }

    // MARK: Chevron

    /// A click: hide when showing, show when hiding. Option-click shows everything.
    /// Showing starts the Hide again after timer.
    func toggle(showAll: Bool = false) async {
        await setMode(showAll ? .showingAll : (state.mode == .hiding ? .showing : .hiding))
        scheduleHideAgain()
    }

    func setMode(_ mode: BarMode) async {
        if mode == .hiding {
            hideAgainTask?.cancel()
            // Positions are only true while icons are showing: read drags first.
            if state.mode != .hiding { await readDrags() }
        }
        state.mode = mode
        save()
        watchForChanges()
        await apply()
    }

    /// Drag-to-section: an app the user ⌘-dragged right of the chevron becomes
    /// Shown, one dragged left becomes Hidden. Only a change of side counts.
    func readDrags() async {
        guard hasAccess else { return }
        let icons = await scan()
        guard let chevronX = icons.first(where: { $0.bundleID == me })?.x else {
            log.notice("drags: chevron position unknown")
            return
        }
        self.chevronX = chevronX
        let now = DragSections.sides(of: icons, chevronX: chevronX, me: me)
        let visible = visibleBundles()
        let moves = DragSections.moves(from: state.sides, to: now, visible: visible, rules: state.rules)
        for (bundle, section) in moves {
            let name = state.rules[bundle]?.name ?? icons.first { $0.bundleID == bundle }?.appName ?? bundle
            state.rules[bundle] = AppRule(bundleID: bundle, name: name, section: section)
            log.notice("drags: \(bundle, privacy: .public) -> \(section.rawValue, privacy: .public)")
        }
        for (bundle, side) in now where visible.contains(bundle) { state.sides[bundle] = side }
    }

    /// Apps whose icons are drawn now, so their positions are true.
    private func visibleBundles() -> Set<String> {
        let running = running()
        guard case .holding(let allowed) = status else { return running }
        // While a list is held, apps outside /Applications hide although allowed.
        let hiddenAnyway = Set(apps.filter { !$0.canStayShown }.compactMap(\.bundleID))
        return Set(allowed).intersection(running).subtracting(hiddenAnyway)
    }

    /// After the chosen delay, hides again. While the menu bar is busy (pointer
    /// in it, a menu or popover open) the delay starts over.
    func scheduleHideAgain() {
        hideAgainTask?.cancel()
        guard state.mode != .hiding, state.hideAgainAfter > 0 else { return }
        let delay = hideAgainUnit * state.hideAgainAfter
        log.notice("hide again: in \(self.state.hideAgainAfter) s")
        hideAgainTask = Task { [weak self] in
            repeat {
                try? await Task.sleep(for: delay)
                if Task.isCancelled { return }
            } while self?.waitingBecauseBusy() == true
            guard let self, self.state.mode != .hiding else { return }
            await self.setMode(.hiding)
        }
    }

    private func waitingBecauseBusy() -> Bool {
        let busy = isMenuBarBusy()
        if busy { log.notice("hide again: menu bar busy, starting over") }
        return busy
    }

    /// Wake, a display change, or a new session: macOS may have dropped the held
    /// list, so hold it again (new before old, no flicker) and re-check running apps.
    func reassert() async {
        status = await hider.reassert()
        await apply()
    }

    /// A microphone or camera turned on: show every app once so macOS's capsule
    /// naming the app appears. Hiding again afterwards stays hidden.
    func captureStarted() async {
        guard state.showAllOnCapture, state.mode != .showingAll else { return }
        guard case .holding = status else { return }
        hideAgainTask?.cancel()
        log.notice("capture started: showing all apps")
        await setMode(.showingAll)
    }

    /// Re-applies the allow-list for the current mode, rules, and running apps.
    @discardableResult
    func apply() async -> HiderStatus {
        let bundles = AllowList.bundles(mode: state.mode, rules: state.rules, running: running(), me: me)
        status = await hider.apply(bundles)
        log.notice("apply \(self.state.mode.rawValue, privacy: .public): \(bundles?.count ?? -1) allowed -> \(String(describing: self.status), privacy: .public)")
        onChange?()
        return status
    }

    // MARK: Apps and sections

    /// Re-reads which apps have icons, gives new apps a section, and re-applies.
    func refresh() async {
        hasAccess = MenuBarScanner.hasAccess || Store.isOverridden
        guard hasAccess else { log.notice("refresh: no Accessibility"); onChange?(); return }
        let started = Date.now
        let icons = await scan()
        if let x = icons.first(where: { $0.bundleID == me })?.x { chevronX = x }
        log.notice("refresh: \(icons.count) icons in \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2)) s")
        for (bundle, count) in Dictionary(grouping: icons.compactMap(\.bundleID), by: { $0 }).mapValues(\.count) {
            iconCounts[bundle] = count
        }
        let running = running()
        var found = Inventory.apps(from: icons, rules: state.rules, me: me, running: running, iconCounts: iconCounts)
        for rule in Inventory.newRules(for: found, existing: state.rules, newAppsGoTo: state.newAppsGoTo) {
            state.rules[rule.bundleID] = rule
        }
        // Keep names current for apps that renamed themselves.
        for app in found where app.isRunning {
            if let bundle = app.bundleID, state.rules[bundle]?.name != app.name { state.rules[bundle]?.name = app.name }
        }
        found = Inventory.apps(from: icons, rules: state.rules, me: me, running: running, iconCounts: iconCounts)
        apps = found
        save()
        await apply()
    }

    func setSection(_ section: MenuSection, for app: MenuBarApp) async {
        guard let bundle = app.bundleID else { return }
        let old = state.rules[bundle]?.section ?? state.newAppsGoTo
        guard old != section else { return }
        state.rules[bundle] = AppRule(bundleID: bundle, name: app.name, section: section)
        undo.registerUndo(withTarget: self) { model in
            Task { await model.setSection(old, for: app) }
        }
        undo.setActionName("Move to \(section.title)")
        save()
        watchForChanges()
        await apply()
    }

    // MARK: Show when hovering

    /// How long the pointer rests in the menu bar before apps come back.
    @ObservationIgnored var hoverDelay: Duration = .seconds(HoverZone.restDelay)
    /// Told when the option changes, so the pointer watcher starts or stops.
    @ObservationIgnored var onHoverSettingChange: ((Bool) -> Void)?
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var pointerInZone = false
    @ObservationIgnored private var shownByHover = false

    func setShowOnHover(_ on: Bool) {
        state.showOnHover = on
        save()
        onHoverSettingChange?(on)
    }

    /// The pointer entered or left the menu bar strip. Resting there shows
    /// Hidden apps; leaving starts Hide again after.
    func pointer(inZone: Bool) {
        guard inZone != pointerInZone else { return }
        pointerInZone = inZone
        log.notice("hover: pointer \(inZone ? "entered" : "left", privacy: .public) (shownByHover=\(self.shownByHover))")
        if inZone {
            guard state.showOnHover, state.mode == .hiding else { return }
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: self?.hoverDelay ?? .seconds(0.4))
                guard let self, !Task.isCancelled, self.pointerInZone, self.state.mode == .hiding else { return }
                self.shownByHover = true
                await self.setMode(.showing)
            }
        } else {
            hoverTask?.cancel()
            hoverTask = nil
            if shownByHover {
                shownByHover = false
                scheduleHideAgain()
            }
        }
    }

    // MARK: Cubby bar

    /// Running Hidden apps, then running Always Hidden apps: what the Cubby bar shows.
    var barApps: (hidden: [MenuBarApp], alwaysHidden: [MenuBarApp]) {
        (apps(in: .hidden).filter(\.isRunning), apps(in: .alwaysHidden).filter(\.isRunning))
    }

    /// What a search in the Cubby bar looks through: Hidden, then Always Hidden,
    /// then Shown apps, so an icon a crowded menu bar pushed out of sight can be reached.
    var searchableApps: [MenuBarApp] {
        barApps.hidden + barApps.alwaysHidden + apps(in: .shown).filter(\.isRunning)
    }

    /// True when a chevron click opens the Cubby bar. Defaults to the bar: on a
    /// crowded menu bar (or a notch) apps shown in place can land out of sight.
    var chevronOpensBar: Bool { state.chevronOpensBar ?? true }

    func setChevronOpensBar(_ on: Bool) {
        state.chevronOpensBar = on
        save()
    }

    /// Opens one app's real menu: shows the app for a moment (in its own spot,
    /// or next to Cubby if its spot is under the notch), presses its icon, and
    /// hides it again 1 second after its menu or popover closes.
    func openApp(_ app: MenuBarApp, icon index: Int = 0) async {
        guard let bundle = app.bundleID, pressing == nil else { return }
        pressing = bundle
        defer { pressing = nil }
        hideAgainTask?.cancel()
        let current = AllowList.bundles(mode: state.mode, rules: state.rules, running: running(), me: me)
        let staleX = await iconPositions(bundle).dropFirst(index).first?.x
        var lifted = false
        if let list = AllowList.adding(bundle, to: current) {
            status = await hider.apply(list)
            lifted = true
        }
        var result = await pressIcon(bundle, index, staleX, lifted)
        if result == .behindNotch {
            // Only Cubby and this app: the icon lands right next to Control Center.
            log.notice("open \(bundle, privacy: .public): out of sight, retrying with Cubby and the app only")
            status = await hider.apply([me, bundle])
            result = await pressIcon(bundle, index, staleX, true)
        }
        log.notice("open \(bundle, privacy: .public): \(String(describing: result), privacy: .public)")
        onChange?()
        if result == .pressed {
            // Wait for the menu or popover to close, then 1 more second.
            repeat { try? await Task.sleep(for: hideAgainUnit) } while isMenuBarBusy()
        }
        await apply()
    }

    // MARK: Show When It Changes

    @ObservationIgnored var iconTexts: (String) async -> [String] = { await MenuBarScanner.texts(ofBundle: $0) }
    @ObservationIgnored var now: () -> Date = { .now }
    /// How often Cubby reads the watched apps' icon text, and how long a changed app shows.
    @ObservationIgnored var watchEvery: Duration = .seconds(3)
    @ObservationIgnored var revealFor: Duration = .seconds(5)
    @ObservationIgnored private var detector = ChangeDetector()
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    /// The app shown because its icon changed, if any.
    private(set) var revealing: String?

    func setShowWhenChanged(_ on: Bool, for app: MenuBarApp) {
        guard let bundle = app.bundleID, state.rules[bundle] != nil else { return }
        state.rules[bundle]?.showWhenChanged = on
        if !on { detector.forget(bundle) }
        save()
        watchForChanges()
    }

    /// Reads the watched apps' icon text every couple of seconds while apps are
    /// hidden. Only Hidden apps with Show When It Changes on are read.
    /// Runs only while apps are hidden and at least one Hidden app is watched,
    /// with timer slack so macOS can batch the wakeups.
    func watchForChanges() {
        let watched = state.rules.values.contains { $0.showWhenChanged && $0.section == .hidden }
        guard watched, state.mode == .hiding else { watchTask?.cancel(); watchTask = nil; return }
        guard watchTask == nil else { return }
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkForChanges()
                let every = self?.watchEvery ?? .seconds(3)
                try? await Task.sleep(for: every, tolerance: every / 3)
            }
        }
    }

    func checkForChanges() async {
        guard state.mode == .hiding, pressing == nil, revealing == nil else { return }
        let running = running()
        for rule in state.rules.values where rule.showWhenChanged && rule.section == .hidden && running.contains(rule.bundleID) {
            let texts = await iconTexts(rule.bundleID)
            guard !texts.isEmpty else { continue }
            if detector.observe(rule.bundleID, texts: texts, now: now()) {
                log.notice("changed: \(rule.bundleID, privacy: .public)")
                await reveal(rule.bundleID)
                return
            }
        }
    }

    /// Shows one Hidden app in the menu bar for a few seconds, then hides it again.
    func reveal(_ bundle: String) async {
        let current = AllowList.bundles(mode: state.mode, rules: state.rules, running: running(), me: me)
        guard let list = AllowList.adding(bundle, to: current) else { return }
        revealing = bundle
        status = await hider.apply(list)
        onChange?()
        try? await Task.sleep(for: revealFor)
        revealing = nil
        await apply()
    }

    // MARK: Shortcuts

    func shortcut(for action: HotKeys.Action) -> Shortcut? {
        action == .toggleHidden ? state.toggleShortcut : state.barShortcut
    }

    /// Registers every saved shortcut (at launch).
    func registerShortcuts() {
        for action in HotKeys.Action.allCases {
            if !registerShortcut(shortcut(for: action), action) {
                shortcutErrors[action] = "Unable to use this shortcut. Try another."
            }
        }
    }

    /// Sets, replaces, or (with nil) clears a shortcut. A refused shortcut keeps the old one.
    func setShortcut(_ shortcut: Shortcut?, for action: HotKeys.Action) {
        shortcutErrors[action] = nil
        if let shortcut {
            guard shortcut.isValid else {
                shortcutErrors[action] = "Add ⌘, ⌥, or ⌃ to this shortcut."
                return
            }
            let other: HotKeys.Action = action == .toggleHidden ? .openBar : .toggleHidden
            guard self.shortcut(for: other) != shortcut else {
                shortcutErrors[action] = "This shortcut is already used in Cubby."
                return
            }
        }
        let old = self.shortcut(for: action)
        guard registerShortcut(shortcut, action) else {
            shortcutErrors[action] = "Unable to use this shortcut. Try another."
            _ = registerShortcut(old, action)
            return
        }
        if action == .toggleHidden { state.toggleShortcut = shortcut } else { state.barShortcut = shortcut }
        save()
    }

    func setSyncWithICloud(_ on: Bool) async {
        state.syncWithICloud = on
        save()
        await iCloud?.setEnabled(on)
    }

    func setNewAppsGoTo(_ section: MenuSection) {
        state.newAppsGoTo = section
        save()
    }

    func setHideAgainAfter(_ seconds: Int) {
        state.hideAgainAfter = seconds
        save()
        if state.mode != .hiding { scheduleHideAgain() }
    }

    func setShowAllOnCapture(_ on: Bool) {
        state.showAllOnCapture = on
        save()
    }

    /// A newly launched app: keep it visible right away (it is on the list as
    /// an app with no rule), then place it once its icon has appeared.
    func appLaunched() async {
        await apply()
        try? await Task.sleep(for: .seconds(1.5))
        await refresh()
    }

    /// Quit Cubby: let go of the list so every icon comes back.
    func prepareToQuit() {
        hideAgainTask?.cancel()
        hider.release()
        status = .idle
    }

    /// Snapshots of the empty state: no rules, no apps (test runs only).
    func clearForSnapshot() {
        guard Store.isOverridden else { return }
        state.rules = [:]
        apps = []
        scan = { [] }
    }

    /// Sample apps for snapshots and the self-test (APP_SEED=1).
    func useSampleApps(_ icons: [MenuBarIcon], rules: [AppRule]) {
        for rule in rules { state.rules[rule.bundleID] = rule }
        scan = { icons }
        running = { Set(icons.compactMap(\.bundleID)) }
    }

    /// Changes the saved state and writes it, for features in other files (profiles).
    func updateState(_ change: (inout CubbyState) -> Void) {
        change(&state)
        save()
    }

    /// Writes the state. Apps whose section changed since the last save get
    /// this moment as their change time, which Sync sections with iCloud compares.
    private func save() {
        let stamp = now()
        for bundle in SectionSync.changedBundles(from: savedRules, to: state.rules) { state.sectionStamps[bundle] = stamp }
        savedRules = state.rules
        do { try state.save(to: storeURL) } catch { log.error("unable to save \(self.storeURL.path): \(error)") }
        onSaved?()
    }

    /// Takes sections merged from iCloud: their change times come from the
    /// other Mac, so they aren't stamped again.
    func takeMergedSections(rules: [String: AppRule], stamps: [String: Date]) async {
        state.rules = rules
        state.sectionStamps = stamps
        savedRules = rules
        save()
        watchForChanges()
        await refresh()
    }
}

/// Where Cubby's rules live: ~/Library/Application Support/Cubby/Cubby.json
nonisolated enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return URL.applicationSupportDirectory.appending(path: "Cubby/Cubby.json")
    }
}
