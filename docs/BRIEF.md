# Cubby

A lightweight menu bar organizer for one Mac user: tuck noisy menu bar apps into a cubby and bring them back with a click or a shortcut.

Bundle id: `com.idrmido.cubby`

## Replaces
Bartender (paid). Also fixes icons lost behind the MacBook notch.

## Main jobs
1. **Hide and show apps.** Click the Cubby chevron (or press the hotkey) to show or hide the Hidden apps. Cubby hides them again after a delay.
2. **Open the Cubby bar.** A glass strip under the menu bar shows the icons of Hidden and Always Hidden apps. Clicking one shows that app's menu bar item for a moment and presses it, so it works even next to the notch.
3. **Sort apps into sections.** In Settings, a checklist of every app with a menu bar item, each set to Shown, Hidden, or Always Hidden. Order within the bar is set by ⌘-dragging in the real menu bar, as macOS already allows.
4. **Tune it in Settings.** Hotkey, hide again after, open at login, icon spacing, and Show When It Changes (opt-in per app).

## Data
No database. Small settings in `UserDefaults`:
- `AppRule`: bundle id, display name, section (shown / hidden / alwaysHidden), showOnUpdate
- `Preferences`: hotkeys, hideAgainAfter, newAppsGoTo, openAtLogin, iconSpacing, showAllOnCapture

## Shape
Menu bar extra only (`LSUIElement`, no Dock icon), plus a Settings window and the floating Cubby bar panel. **macOS 27 or later** (this Mac runs 27.2.1). Local data. Works offline. No accounts, no telemetry. Direct build, not the App Store.

## System hooks
- **Hiding engine:** the private `MenuBarClientCore` allow-list, the same approach as Hidden Bar's macOS 27 engine.
  - Hiding works per app, not per icon.
  - System items always stay visible.
  - The engine sits behind one protocol, so an OS update can swap it out.
- **Accessibility:** to find other apps' menu bar items and press them with AXPress. Cubby never moves the cursor and never posts drag events.
- **No Screen Recording in version one:** the Cubby bar uses `NSWorkspace` app icons, not screenshots.
- **Hotkey:** a global shortcut toggles the Hidden section and the Cubby bar.
- **Launch at login:** `SMAppService`.
- **Show on update:** an AX watch on the title and description of hidden items, with a cooldown. It needs no Screen Recording.
- **Icon spacing:** `NSStatusItemSpacing` / `NSStatusItemSelectionPadding` in `defaults -currentHost`, then offer to relaunch the affected apps.
- **All four probes passed on 27.2.1.** The results and gotchas are in docs/research/menu-bar-hiding.md:
  - The app must run from an Applications folder.
  - AXPress blocks until the menu closes.
  - Sign every build with the same identity.

## Reference
Hidden Bar's `NativeVisibilityEngine` (engine), the Thaw/Ice bars (the strip under the menu bar), Bartender 7 (features). Their behavior only, not their looks.

## Look
Native macOS 27 with Liquid Glass (`NSGlassEffectView` for the Cubby bar) and the system accent color. Decided with the user: it should disappear into the OS.

## Not in version one (decided by the agent from the research)
- macOS 26 support (needs a second engine)
- Hiding individual icons within one app
- Show-on-update for icons that change only in pixels (needs Screen Recording)
- Profiles and triggers
- Menu bar styling
- Reveal on hover or scroll
- Search palette
- Drag layout editor in Settings
- Later: iCloud sync of settings
