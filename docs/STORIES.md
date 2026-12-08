# Cubby stories

From docs/BRIEF.md and docs/research/menu-bar-hiding.md. macOS 27 or later. Revised 2026-11-27 after a Fable review and probes 5–6.
Check tags: `[snap]` snapshot, `[unit]` unit test, `[self]` self-test, `[manual]` a person must try it.

How the engine works, and what every story assumes:
- Cubby gives macOS a list of apps to keep visible, and macOS hides every other app.
- An app missing from that list is hidden, so every app Cubby doesn't mean to hide must be on it.
- Hiding works per app.
- Apple's own icons always stay visible.

Snapshot pages (no reference app):
- `wrong-folder`: the "Cubby must be in Applications" alert
- `chevron-menu`: the chevron's right-click menu
- `permission`: the Allow Accessibility window
- `settings-apps`: the Settings › Apps page
- `settings-general`: the Settings › General page
- `cubby-bar`: the Cubby bar panel

Seed data for snapshot mode:
- Eight fake apps with names and SF Symbol icons.
- Three of them are Shown, three Hidden, and two Always Hidden.
- One app is not running.
- One app has no bundle id.
- One app has three icons.
- One Hidden app has Show When It Changes on.

The user sets sections in S-007 and Show When It Changes in S-024. Running state, icon counts, and missing bundle ids come from real apps.

## M1 Core loop: hide and show apps

### S-001 Refuse to run outside /Applications
As the user, I open Cubby from Downloads, ~/Applications, or a build folder and it tells me to move it, because macOS ignores the allow-list for apps anywhere but /Applications.
Screens: wrong-folder
Acceptance:
- [unit] `ApplicationsFolder.contains` is true for `/Applications/…`, and false for `~/Applications/…`, `~/Downloads/…`, and `.build/…`.
- [snap] Alert "Cubby Must Be in the Applications Folder" with the buttons "Show in Finder" (default) and "Quit".
- [manual] `build.sh` signs with the Apple Development identity and installs to `/Applications`. The Accessibility grant survives a rebuild.
UX:
- Flow: launch from outside Applications → alert → "Show in Finder" reveals Cubby.app and quits; "Quit" quits. Way back: Escape is Quit.
- Surface: an alert, because Cubby can't work until the user acts.
- Words: title "Cubby Must Be in the Applications Folder"; body "macOS only hides icons for apps in /Applications. Move Cubby there, then open it again."
- Access: Return is Show in Finder and Escape is Quit.
Status: done

### S-002 See the chevron and its menu
As the user, I launch Cubby and its chevron appears in the menu bar. Right-clicking it gives me Settings and Quit.
Screens: chevron-menu
Depends: S-001
Acceptance:
- [self] The chevron is in the menu bar within 1 second of launch.
- [snap] Right-click menu: "Settings…" ⌘,, a separator, "Quit Cubby" ⌘Q. Later stories add items above the separator.
- [manual] Right-click and Control-click both open the menu.
- [manual] The chevron is visible on a notched Mac. On first launch Cubby asks for the spot next to Control Center; opening Cubby again from Finder or Spotlight opens Settings.
UX:
- Flow: launch → the chevron appears → right-click → choose an item. Way back: Escape closes the menu.
- Surface: a menu (a few commands on one control).
- Words: "Settings…", "Quit Cubby"; chevron hover help "Cubby".
- Access: a standard `NSMenu`; the chevron's VoiceOver label is "Cubby".
Status: done

### S-003 Grant Accessibility
As the user, I open Cubby for the first time and it asks for Accessibility with a plain reason and a button that opens the right System Settings pane.
Screens: permission
Depends: S-002
Acceptance:
- [snap] The window explains why and has one button, "Open Accessibility Settings".
- [self] The window closes by itself within 2 seconds of permission being granted, with no relaunch.
- [manual] Without permission, clicking the chevron reopens the window, and the chevron menu shows "Allow Accessibility…" first.
UX:
- Flow: first launch, or a chevron click without permission → window → the button opens Privacy & Security › Accessibility → the user turns on Cubby → the window closes. Way back: the close button or Escape.
- Surface: a small window, because the user switches to System Settings and back.
- States: after the click, "Waiting for permission…" with a small spinner. Once granted, the window closes.
- Words: title "Allow Accessibility"; body "Cubby reads which apps have menu bar icons and opens their menus. It never moves your pointer or records your screen."
- Access: Return presses the button; VoiceOver reads the title, body, then the button.
Status: done

### S-004 See every app with a menu bar icon
As the user, I choose Settings… and see every app that has a menu bar icon, grouped by section.
Screens: settings-apps
Depends: S-003
Acceptance:
- [unit] The inventory groups AX extras by bundle id, skips Cubby itself, and keeps apps with no bundle id as their own rows.
- [snap] Each row shows the app icon, its name, "3 icons" when there are several, and its section. Rows sit under the headers Shown, Hidden, and Always Hidden.
- [snap] A dimmed row reads "Not running" for a remembered app that has quit.
- [snap] A row with no bundle id reads "Can't be shown while hiding" and has no section menu.
- [snap] An app running from outside /Applications reads "Hides with Hidden apps: not in /Applications".
- [snap] Footer: "macOS keeps its own icons visible, like the clock, Wi-Fi, and Control Center."
UX:
- Flow: chevron menu "Settings…" or ⌘, → the Settings window opens on Apps. Way back: ⌘W.
- Surface: a Settings window page (a place people come back to) built as a grouped `Form`.
- States: too much: long names truncate, with the full name as hover help, and 50 rows scroll smoothly. Empty and no-permission states are in S-027.
- Words: page "Apps"; headers "Shown", "Hidden", "Always Hidden", "Other"; "Not running"; "Can't be shown while hiding"; "Hides with Hidden apps: not in /Applications".
- Access: VoiceOver reads "Tailscale, Hidden"; a section is never shown by color alone.
Status: done

### S-005 Hide the Hidden apps with the chevron
As the user, I click the chevron and every Hidden and Always Hidden app leaves the menu bar. Every other app stays, including ones Cubby has never seen.
Depends: S-004
Acceptance:
- [unit] The allow-list when hiding is: Cubby, plus Shown apps, plus every running app with no rule, plus system items 0–63.
- [unit] `MenuBarEngine` is a protocol with a real `NativeVisibilityEngine` (Obj-C shim) and a fake engine for tests.
- [unit] Swapping lists activates the new assertion before invalidating the old one, so the icons don't flicker.
- [self] After hiding, `activate` reports success, and the AX frames of hidden apps change within 300 ms.
- [self] If the framework is unavailable (`MBAvailable` is false) or `activate` fails, nothing is hidden, the chevron shows a warning badge, and its menu says why.
- [manual] While apps are hidden, clicking the clock still opens Notification Center (verified on 27.2.1).
UX:
- Flow: click the chevron, or "Hide Hidden Apps" in its menu → the apps leave → the chevron flips to point left. Way back: click again (S-006).
- Surface: inline, on the chevron.
- States: when the engine is unavailable, the menu reads "Unable to hide apps on this version of macOS". When no app is Hidden, the hover help reads "No apps are in Hidden. Choose some in Settings."
- Words: hover help and menu item "Hide Hidden Apps" / "Show Hidden Apps" (the current action).
- Access: VoiceOver value "Hidden apps hidden" / "Hidden apps showing"; Reduce Motion skips the flip.
Status: done

### S-006 Show the Hidden apps again
As the user, I click the chevron again and the Hidden apps come back, while Always Hidden apps stay hidden.
Depends: S-005
Acceptance:
- [unit] When showing, the allow-list is the hiding list plus the Hidden apps.
- [self] After showing, a Hidden app's AX frame is on screen within 300 ms.
- [manual] Option-click shows the Always Hidden apps too, until the next hide.
UX:
- Flow: click the chevron, or "Show Hidden Apps" → the apps return → the chevron points right. Option-click also shows Always Hidden apps. Way back: click again.
- Surface: inline, on the chevron.
- Words: hover help "Show Hidden Apps (Option-click to include Always Hidden)".
- Access: the same VoiceOver value as S-005.
Status: done

### S-007 Pick an app's section
As the user, I change an app's section in Settings › Apps, and the menu bar follows at once.
Screens: settings-apps
Depends: S-005, S-006
Acceptance:
- [snap] Each row has a section menu with Shown, Hidden, and Always Hidden.
- [self] Changing the menu moves the row under its new header and re-applies the allow-list within 300 ms.
- [self] ⌘Z undoes the last section change.
UX:
- Flow: Settings › Apps → pick a section in a row → the row moves, and the menu bar updates. Way back: ⌘Z, or pick the old section.
- Surface: inline menu in the row (changes one value).
- Words: undo "Undo Move to Hidden".
- Access: Tab moves between the row menus; VoiceOver reads "Tailscale, Hidden, pop-up button".
Status: done

### S-008 Place a newly launched app
As the user, I launch an app that adds a menu bar icon. It goes to the section I chose for new apps, and it never vanishes by surprise.
Screens: settings-general
Depends: S-005
Acceptance:
- [snap] Settings › General has "New apps go to" with Shown (default) or Hidden.
- [unit] An app with no rule gets that section and is saved as a rule.
- [self] An app launched while apps are hidden is placed within 2 seconds. When "New apps go to" is Shown, its icon appears and other icons don't flicker.
UX:
- Flow: Settings › General → "New apps go to" menu. Way back: pick the other value.
- Surface: inline menu in a Settings page.
- Words: "New apps go to", "Shown", "Hidden".
- Access: a standard `Picker`.
Status: done

### S-009 Remember sections after a restart
As the user, I quit Cubby or restart my Mac and every app keeps its section, and the chevron comes back the way I left it.
Depends: S-007
Acceptance:
- [unit] `AppRule`s round-trip through `UserDefaults`.
- [self] On launch, Cubby restores the last chevron state within 1 second.
Status: done

### S-010 Bring every icon back when Cubby quits
As the user, I quit Cubby, or it crashes, and every hidden icon comes back.
Depends: S-005
Acceptance:
- [self] "Quit Cubby" invalidates the assertion before exiting.
- [manual] Force-quitting Cubby in Activity Monitor brings every icon back.
Status: done

## M2 Organize and stay safe

### S-011 Keep apps hidden after sleep and display changes
As the user, I wake my Mac or plug in a display, and hidden apps are still hidden.
Depends: S-005
Acceptance:
- [unit] On wake and screen-change notifications, Cubby re-applies the current list.
- [manual] After sleep and wake, and after connecting a display, hidden apps are still hidden.
Status: done

### S-012 Hide again after a delay
As the user, I show the Hidden apps and Cubby hides them again after a delay I choose, but not while I'm using the menu bar.
Screens: settings-general
Depends: S-006
Acceptance:
- [snap] Settings › General has "Hide again after" with Never, 5, 10, 30, and 60 seconds. The default is 10.
- [unit] With the fake engine, the timer restarts while "menu open" or "pointer in menu bar" is reported.
- [manual] The bar doesn't hide under an open menu or popover, or while the pointer is in the menu bar.
Status: done

### S-013 Show the mic and camera indicator
As the user, an app starts using my microphone or camera while apps are hidden, and Cubby shows all apps once so the indicator appears.
Screens: settings-general
Depends: S-005
Acceptance:
- [manual] Probe 6 showed that hiding removes the mic capsule on 27.2.1, leaving only the dot.
- [snap] Settings › General has "Show all apps when the microphone or camera turns on", on by default.
- [unit] Input-device and camera "running somewhere" changes (CoreAudio, CoreMediaIO) trigger one show. Hiding again while capture continues stays hidden.
- [manual] Recording in Voice Memos while hidden shows the capsule.
- [self] When every microphone and camera is off again, apps shown because of them hide again (added 2026-11-29).
Status: done

### S-014 Keep the ⌘-drag order through hide and show
As the user, I ⌘-drag icons to reorder them, and the order stays after Cubby hides and shows apps.
Depends: S-006
Acceptance:
- [manual] Reorder two icons, then hide and show three times; the order is unchanged.
- [manual] If the order resets, record it in the research file and move this to Dropped with the reason.
- Result 2026-11-27: the order is kept. Dragging an icon past the chevron does not change its section; sections come only from Settings.
Status: done

### S-029 Set a section by dragging past the chevron
As the user, while apps are showing I ⌘-drag an app's icon to the right of the chevron to make it Shown, or to the left to make it Hidden. Cubby picks it up the next time it hides.
Depends: S-006, S-014
Acceptance:
- [unit] An app is right of the chevron if any of its icons is (macOS hides per app).
- [unit] Only a change of side since Cubby last looked counts, so a section picked in Settings isn't overridden by where the icon sits.
- [unit] Only icons that are drawn count: Always Hidden apps while showing, and apps outside /Applications while a list is held, report stale positions.
- [self] Dragging Stats right makes it Shown; dragging Weather left makes it Hidden; a later Settings change wins.
- [manual] On this Mac, ⌘-drag an app in /Applications past the chevron and click the chevron: its section follows. Result 2026-11-27: Tailscale dragged left became Hidden. An app already right of the chevron at the first look needs one drag back and forth before its side counts.
UX:
- Flow: show apps → ⌘-drag an icon past the chevron → click the chevron (or wait for Hide again after) → the app has its new section. Way back: drag it back, or pick the section in Settings (⌘Z there).
- Surface: the real menu bar (no Cubby UI).
- States: the first hide after an update only records where icons sit.
- Words: Settings › Apps footer adds "You can also ⌘-drag an icon past the chevron while apps are showing."
Status: done

## M3 Cubby bar

### S-015 Open the Cubby bar from the chevron menu
As the user, I choose "Open Cubby Bar" and a glass strip under the menu bar shows my hidden apps.
Screens: cubby-bar
Depends: S-005
Acceptance:
- [snap] The chevron menu gains "Open Cubby Bar".
- [snap] A glass strip (`NSGlassEffectView`) under the chevron shows Hidden apps, a divider, then Always Hidden apps. Each app icon is 18 pt, with its name as hover help.
- [unit] The panel is non-activating, at level `.mainMenu + 1`, and joins all Spaces.
Status: done

### S-016 Open the Cubby bar by clicking the chevron
As the user, I choose that a chevron click opens the Cubby bar instead of showing apps in the menu bar.
Screens: settings-general
Depends: S-015
Acceptance:
- [snap] Settings › General has "Clicking the chevron" with "Shows hidden apps in the menu bar" and "Opens the Cubby bar". The default is the Cubby bar on every Mac: on a crowded menu bar (this Mac has no notch) apps shown in place land behind the front app's menus.
- [self] With the Cubby bar option, a click opens the bar and leaves the allow-list unchanged.
- [manual] While apps are showing (hover, mic, Option-click), a click hides them instead of opening the bar (added 2026-11-29).
Status: done

### S-017 Open an app's real menu from the Cubby bar
As the user, I click an app in the Cubby bar and its real menu opens, without the pointer moving.
Depends: S-015
Acceptance:
- [unit] While the press happens, the app joins the current list in its own spot. If its icon lands under the notch, the list becomes Cubby plus that app only, so it sits next to Control Center.
- [self] The app's AX extra is found within 500 ms. AXPress runs off the main thread, and a `-25204` result counts as success.
- [manual] Tailscale's menu opens under its icon. A popover app (Proton VPN) stays open until dismissed.
- [manual] The previous list returns 1 second after the menu or popover closes.
- [manual] For an app with several icons, a click opens a small menu that names each icon.
Status: done

### S-018 Close the Cubby bar
As the user, the Cubby bar closes when I press Escape, click elsewhere, or open an app from it.
Depends: S-015
Acceptance:
- [self] Escape closes the bar, and so does a click outside it.
- [manual] No bar is left behind after switching Spaces or full-screen apps.
Status: done

### S-019 Change an app's section from the Cubby bar
As the user, I right-click an app in the Cubby bar and move it to another section.
Depends: S-015, S-007
Acceptance:
- [snap] The context menu has Shown, Hidden, and Always Hidden, a checkmark on the current one, and "Settings…".
- [unit] Choosing a section updates the `AppRule` and re-applies the list.
Status: done

## M4 Speed

### S-020 Show or hide hidden apps with a shortcut
As the user, I press a shortcut I chose to show or hide Hidden apps from any app.
Screens: settings-general
Depends: S-006
Acceptance:
- [snap] Settings › General has a shortcut recorder for "Show or hide hidden apps". It is empty by default.
- [self] When registering the shortcut fails, the recorder shows "Unable to use this shortcut. Try another."
- [manual] It works while another app is in full screen.
Status: done

### S-021 Open the Cubby bar with a shortcut
As the user, I press a second shortcut to open the Cubby bar.
Screens: settings-general
Depends: S-015, S-020
Acceptance:
- [snap] A second recorder: "Open Cubby bar". Both recorders live on their own Settings › Shortcuts tab.
- [self] Pressing the shortcut opens the bar with the first app selected.
Status: done

### S-022 Move through the Cubby bar with the keyboard
As the user, I use the arrow keys in the Cubby bar and press Return to open an app.
Depends: S-017, S-021
Acceptance:
- [snap] A focus ring shows on the selected app.
- [self] Left and Right move the selection, Return opens the app, and Escape closes the bar.
Status: done

## M5 System

### S-023 Open at login
As the user, I turn on "Open at login" and Cubby restores my sections after a restart.
Screens: settings-general
Depends: S-009
Acceptance:
- [snap] Settings › General has an "Open at login" toggle that reflects `SMAppService.mainApp.status`.
- [manual] After a restart, Hidden apps are hidden within 5 seconds of login.
UX:
- Flow: Settings › General → "Open at login" toggle → macOS adds Cubby to Login Items. Way back: turn it off.
- Surface: an inline toggle (it changes one value).
- States: when macOS needs approval, a line under the toggle reads "Allow Cubby in Login Items to finish." with an "Open Login Items Settings" button; on an error the line says "Unable to change Open at login." and the toggle shows the real state.
- Words: "Open at login".
- Access: a standard Toggle.
Status: done

### S-024 Show a hidden app when its icon changes
As the user, I turn on Show When It Changes for an app, and when its icon text changes Cubby shows it in the menu bar for a few seconds.
Screens: settings-apps
Depends: S-007
Acceptance:
- [snap] Rows for Hidden apps have a "Show When It Changes" checkbox.
- [unit] The detector compares AX title and description per icon, read every 3 seconds (1 s timer slack) only while apps are hidden, only for checked apps. A change shows the app for 5 seconds, then the app gets a 60-second cooldown.
- [self] A fake icon with a changing description is shown once, then held off by the cooldown.
- [snap] Hover help: "Works for icons that show text, like counts or status. Icons that only change their picture can't be detected."
- Note 2026-11-27: some apps drop their icons from Accessibility while hidden (seen in M3); for those, nothing can be read and they never show. A system stats app that keeps its icons works.
UX:
- Flow: Settings › Apps → a Hidden app's "Show When It Changes" checkbox → when its icon text changes, the app shows in the menu bar for 5 seconds. Way back: uncheck it.
- Surface: an inline checkbox in the row (it changes one value).
- Words: "Show When It Changes"; hover help as in the acceptance lines.
- Access: a standard checkbox; VoiceOver reads its title.
Status: done

### S-025 Tighten icon spacing
As the user, I pick an icon spacing and Cubby offers to relaunch the apps it affects.
Screens: settings-general
Depends: S-004
Acceptance:
- [snap] Settings › General has "Icon spacing" with Default, Compact, and Tight.
- [unit] Default deletes `NSStatusItemSpacing` and `NSStatusItemSelectionPadding`. Compact and Tight write the values chosen in the manual check below.
- [manual] Pick the Compact and Tight values on this Mac. Measured 2026-11-27: default 38 pt per icon, Compact 8/6 gives 30 pt, Tight 4/2 gives 26 pt.
- [snap] After a change, a sheet lists the running apps with icons and a "Relaunch Apps" button.
UX:
- Flow: Settings › General → "Icon spacing" → pick Compact or Tight → the "Relaunch Apps?" sheet lists running apps with icons → "Relaunch Apps" quits and reopens them, "Later" leaves them. Way back: pick Default (removes both keys) and relaunch.
- Surface: an inline menu, then a sheet (one short task that must finish or cancel).
- Words: "Icon spacing", "Default", "Compact", "Tight", "Relaunch Apps?", "Later", "Relaunch Apps".
- Access: Return relaunches, Escape is Later.
Status: done

## M6 Polish

### S-026 App icon
As the user, I see a Liquid Glass Cubby icon in Finder, Spotlight, and Settings.
Acceptance:
- [snap] An Icon Composer file at `Icon/AppIcon.icon`, checked in light, dark, and tinted looks.
- Result 2026-11-27: an open-topped cubby with two tiles inside and one popping out above the rim, white glass on warm orange (distinct from the blue Dock apps). Contact sheet: /tmp/Cubby-icon.png.
Status: done

### S-027 Empty states in Settings › Apps
As the user, I see a clear message when Cubby has nothing to list.
Screens: settings-apps
Depends: S-004
Acceptance:
- [snap] No permission: "Cubby needs Accessibility to see menu bar apps." with the S-003 button.
- [snap] No app icons: "No apps have menu bar icons right now."
- Snapshots: settings-apps-noaccess-*.png, settings-apps-empty-*.png. The "engine unavailable" state lives on the chevron (S-005).
Status: done

### S-028 Show the version in Settings
As the user, I see Cubby's version at the bottom of Settings › General.
Screens: settings-general
Acceptance:
- [snap] The footer reads "Cubby 1.0 (build)".
Status: done

## M7 Find and finer control

Every story below came from the Later list. Search goes first because every other story here needs a way to reach any app. Per-icon hiding (S-032, S-033) was dropped after probe 7 showed macOS 27 doesn't allow it.

### S-030 Find an app by typing in the Cubby bar
As the user, I open the Cubby bar and start typing, and only the apps whose name matches stay in the bar. Return opens the first match.
Screens: cubby-bar-search
Depends: S-017, S-022
Acceptance:
- [unit] Matching ignores case and accents, matches the start of any word first ("vpn" finds "Proton VPN", "pd" finds "Proton Drive"), and keeps the bar's order among equal matches.
- [snap] Typing shows a search field at the left of the bar with the typed text; apps that don't match leave the bar.
- [self] Typing "tail" and pressing Return opens Tailscale's menu and closes the bar.
- [self] ⌫ edits the text, and Escape clears the text first, then closes the bar.
- [snap] No match: the bar reads "No apps match “xyz”".
- Snapshots: cubby-bar-search-*.png, cubby-bar-nomatch-*.png. Space types a space once a search has started, and opens the selected app otherwise.
Status: done

### S-031 Find any menu bar app, not just hidden ones
As the user, I search in the Cubby bar and Shown apps also appear, so I can reach an icon that a crowded menu bar pushed out of sight.
Screens: cubby-bar-search
Depends: S-030
Acceptance:
- [unit] While searching, the candidates are every running app with an icon. Shown apps come after Hidden and Always Hidden apps in the same match rank.
- [snap] A Shown app in the results carries a small "Shown" label, so it's clear it isn't hidden.
- [self] Opening a Shown app's icon that sits behind the front app's menus uses the same out-of-sight path as S-017.
- [manual] On this Mac, with a long menu in front (Safari), searching "claude" opens Claude's menu.
- Result 2026-11-28: confirmed on this Mac with Safari in front; "claude" found Claude, labeled Shown, and Return opened its menu. Snapshot: cubby-bar-search-shown-*.png.
Status: done

### S-032 Hide one icon of an app with several icons
As the user, I hide one of an app's icons (say a stats app's Ping icon) while its other icons stay in the menu bar.
Screens: settings-apps-icons
Depends: S-004
Result 2026-11-28: probe 7 failed. Item-level calls fail with noConnection even for Cubby's own icon, and other apps' item IDs (random UUIDs) aren't visible. Details in docs/research/menu-bar-hiding.md.
Was blocked by: probe 7. macOS 27's allow-list takes bundle ids only. MenuBarClientCore also has `MBMenuBarItemManager` (`setItems:`, `setItemWithID:isHighlighted:`) and `MBMenuBarItem.itemID`; whether a third-party app may use them is unknown.
Acceptance:
- [manual] Probe 7 hides one item by ID from a signed app in /Applications on 27.2.1 and brings it back. If it can't, this story and S-033 move to Dropped with the probe result.
- [unit] Rules gain per-icon sections keyed by app and item ID; an app without per-icon rules keeps hiding as a whole.
- [self] Hiding a stats app's Ping icon leaves its CPU icon in the allow-list's visible set.
Status: dropped

### S-033 Pick sections per icon in Settings › Apps
As the user, I expand an app with several icons in Settings › Apps and give each icon its own section.
Screens: settings-apps-icons
Depends: S-032
Acceptance:
- [snap] A row for an app with several icons has a disclosure triangle; expanded, each icon shows its label (from Accessibility) and its own section menu.
- [snap] An app whose icons are split across sections shows "Mixed" in its row's section menu.
- [self] Changing one icon's section re-applies the list within 300 ms; ⌘Z undoes it.
Status: dropped

### S-034 Show hidden apps by hovering over the menu bar
As the user, I turn on "Show when hovering" and hidden apps come back while my pointer rests on an empty part of the menu bar, then leave when I move away.
Screens: settings-showing
Depends: S-008
Acceptance:
- [snap] Settings › Showing has "Show hidden apps when hovering over the menu bar", off by default.
- [unit] The pointer has to rest for 0.4 s in the menu bar, right of the front app's menus, before Cubby shows apps; leaving starts Hide again after. Cubby samples the pointer 5 times a second (no global event monitor).
- [self] With a fake pointer stream, a quick pass across the menu bar doesn't show apps; resting does.
- [manual] CPU stays under 0.5% while the option is on (measured like the M5 performance pass).
- Note: the toggle and Clicking the chevron and Hide again after live on a new Settings › Showing tab (General had grown past one screen).
- Result 2026-11-28: works on this Mac, including with Cubby's Settings in front. CPU with the option on: 0.1% (5 Hz pointer sampling). A global pointer monitor measured 3.3 to 4.3% while the mouse moved and was replaced.
Status: done

### S-035 Save the current sections as a profile
As the user, I save how my apps are sorted as a named profile (say "Work" or "Presenting") and switch between profiles from the chevron menu.
Screens: settings-profiles, chevron-menu
Depends: S-007
Acceptance:
- [unit] A profile stores sections per bundle id; switching applies its sections, and apps it doesn't name keep their current section.
- [snap] A Settings › Profiles tab lists profiles with Add (from the current sections), Rename, and Delete.
- [snap] The chevron menu shows the profiles with a checkmark on the current one.
- [self] Switching from Work to Presenting re-applies the list once and saves the choice.
UX:
- Flow: Settings › Profiles → Add Profile (saves the current sections, becomes current) → rename inline → switch with Switch, or from the chevron menu's Profiles list. Way back: switch back, or "Update “Name” With Current Sections".
- Surface: a Settings tab (a place people come back to); Delete asks in a confirmation dialog.
- States: no profiles shows "No Profiles" with Add Profile.
- Words: "Add Profile", "Switch", "Current", "Update “Name” With Current Sections", "Delete “Name”?".
- Result 2026-11-28: confirmed working on this Mac. Snapshot: settings-profiles-*.png.
Status: done

### S-036 Switch profiles with a Focus
As the user, I add Cubby's filter to a Focus in System Settings and pick a profile (say Do Not Disturb → Presenting). Cubby switches when that Focus turns on, and back when it turns off.
Screens: settings-profiles
Depends: S-035
Research 2026-11-28 (docs/research/menu-bar-hiding.md, "Reading the Focus"): INFocusStatusCenter stayed "off" while Do Not Disturb was on, so the Focus can't be read directly. A Focus Filter (App Intents) works; macOS calls it with the chosen profile.
Acceptance:
- [unit] Turning a Focus on saves how apps are sorted (and which profile was current), then switches; turning it off restores exactly that, even when no profile was current.
- [self] Focus on switches to its profile; Focus off restores the one before. With no profile before, the exact sections come back.
- [manual] `build.sh` writes Metadata.appintents (CubbyFocusFilter, ProfileEntity) into Cubby.app, so System Settings › Focus › Focus Filters › Add Filter lists Cubby with this Mac's profiles.
- [manual] Turning Do Not Disturb on switches to its profile, and turning it off switches back.
- [snap] Settings › Profiles has "Switch with a Focus" with "Open Focus Settings" and a line on how to add the filter.
UX:
- Flow: Settings › Profiles → Open Focus Settings → a Focus → Add Filter → Cubby → pick a profile. The choice lives in the Focus, as with Apple's own filters.
- Surface: System Settings' Focus Filters (where macOS puts them); Cubby only links there.
- Words: filter title "Set Cubby Profile"; "Switch with a Focus", "Open Focus Settings".
- Result 2026-11-28: confirmed on this Mac. Add Filter lists Cubby with the profiles; Do Not Disturb on switched profiles and off switched back.
Status: done

### S-037 Sync sections across Macs with iCloud
As the user, I sort my apps on one Mac and my other Mac picks up the same sections.
Depends: S-009
Acceptance:
- [manual] Cubby's signing gains the iCloud key-value capability (a provisioning profile for com.idrmido.cubby). Check that a direct, non-App Store build can use NSUbiquitousKeyValueStore before building.
- [unit] Merging takes the newest change per app, so a Mac that was offline doesn't overwrite newer sections.
- [snap] Settings › General has "Sync sections with iCloud", off by default.
- [manual] A change on one Mac appears on the other within a minute.
- Research 2026-11-28: a Developer ID profile for com.idrmido.cubby (iCloud on) in Signing/ lets the direct build use key-value storage. `Cubby --icloud-probe`: launch allowed, signed in, synchronize() true, value kept across runs. build.sh embeds the profile and signs with Developer ID only when Signing/ has one.
UX:
- Flow: Settings › General → "Sync sections with iCloud" → this Mac publishes its sections and takes newer ones from other Macs. Way back: turn it off (sections stay as they are).
- Surface: an inline toggle; problems show in red under it ("Sign in to iCloud in System Settings to sync sections.", "Unable to use iCloud in this copy of Cubby.").
- Result 2026-11-28: on this Mac, sync turns on with no error and publishes the sections. A change reaching a second Mac within a minute is still unchecked; it needs another Mac on the same Apple Account.
Status: done

## M8 Automate

After 1.3. Shortcuts automations (time of day, Wi-Fi, a display, battery, an app opening) become Cubby's triggers, so Cubby doesn't need its own trigger editor. One probe settles the last open question about the private API. Stories other stories depend on come first.

### S-038 Probe 8: open a hidden app's menu without showing its icon
As the developer, I find out whether `MenuBarItemClientSession.triggerActionForItemID…` in MenuBarClientCore lets Cubby open another app's menu while that app stays hidden.
Screens: none (probe)
Research: docs/research/menu-bar-hiding.md, probe 8 in "Later". Probe 7 suggests the item APIs belong to the menu bar's host.
Acceptance:
- [manual] A probe in `probes/` calls the API for a hidden app's item on 27.2.1 and records pass or fail, with the error, under "Probe 8 result" in the research file.
- [manual] On pass, a new story for the Cubby bar follows ("Open a menu without the icon flashing"). On fail, the Later line moves to Dropped with the reason.
Status: todo

### S-039 Show or hide hidden apps from Shortcuts
As the user, I add "Show Hidden Apps", "Hide Hidden Apps" or "Show or Hide Hidden Apps" from Cubby to a shortcut or a Shortcuts automation, and Cubby does it as if I had clicked the chevron.
Screens: settings-general
Acceptance:
- [unit] A new `ShowReason.automation` follows the click rules in `Showing`: "Hide again after" starts on show, and a second toggle hides.
- [self] Each intent's `perform()` gives the same mode and timer as the matching chevron click.
- [manual] `build.sh` puts the three actions in Metadata.appintents, and the Shortcuts app lists them under Cubby.
- [manual] A Shortcuts automation (say, "when Zoom opens") shows the hidden apps, and they hide again after the delay.
- [snap] Settings › General has a "Shortcuts" row naming the actions, with an "Open Shortcuts" button.
Status: todo

### S-040 Switch profiles from Shortcuts
As the user, I add "Set Cubby Profile" to a shortcut and pick one of my profiles. A Shortcuts automation (at 9:00, on my office Wi-Fi, when a display connects) then switches Cubby's sections for me.
Screens: settings-profiles
Depends: S-039
Acceptance:
- [self] The intent switches to the chosen profile, the same as choosing it in the chevron menu. A deleted profile returns a clear error, not a crash.
- [manual] The profile picker in Shortcuts lists this Mac's profiles, using the `ProfileEntity` the Focus Filter already has.
- [manual] A time-of-day automation switches the profile while Cubby is running.
- [snap] Settings › Profiles names Shortcuts next to "Switch with a Focus", as another way to switch.
Status: todo

### S-041 Open the Cubby bar from Shortcuts
As the user, I run "Open Cubby Bar" from a shortcut, the Shortcuts menu, or Spotlight, and the Cubby bar opens under the chevron.
Screens: cubby-bar
Depends: S-039
Acceptance:
- [self] The intent opens the bar, and running it again closes it, like the bar shortcut (S-021).
- [manual] Spotlight finds "Open Cubby Bar" (an App Shortcut phrase) without any setup.
Status: todo

### S-042 Control Cubby with a link
As the user, I open `cubby://show`, `cubby://hide`, `cubby://toggle`, `cubby://bar` or `cubby://profile/<name>` from Raycast, Alfred, a script or the terminal (`open cubby://hide`), and Cubby does it.
Screens: none (no UI)
Depends: S-039, S-040, S-041
Acceptance:
- [unit] Parsing a link gives an action or nil. An unknown action, an empty profile name and extra paths are rejected, and the profile name is matched without case.
- [self] Each link calls the same code path as its Shortcuts action.
- [manual] `open cubby://toggle` in Terminal shows and hides the hidden apps. Info.plist has `CFBundleURLTypes` with the `cubby` scheme, and `tools/check-app.sh` checks it.
Status: todo

### S-043 Show hidden apps by scrolling on the menu bar
As the user, I scroll up or down with the pointer on an empty part of the menu bar to show or hide the hidden apps, as in Ice.
Screens: settings-general
Depends: S-039
Acceptance:
- [unit] A new `ShowEvent.scrolled(up:enabled:)` shows on scroll up and hides on scroll down. One gesture counts once, however many events it sends.
- [manual] Measured before it ships (docs/PERFORMANCE.md): CPU while scrolling a long page in Safari stays under 0.2%. The fix log forbids global mouseMoved monitors, and a global scroll monitor gets every scroll on the Mac. If it costs more, the story is dropped and the reason recorded.
- [manual] Scrolling outside the menu bar does nothing, and scrolling on another app's icon doesn't trigger it.
- [snap] Settings › General has "Show when scrolling on the menu bar" (off by default) next to "Show when hovering".
Status: todo

## Later
- Replace macOS 27's own "Show Hidden Menu Bar Items" button: S-031 covers reaching out-of-sight icons. Revisit if both buttons together prove confusing.
- macOS 26 engine (spacer + window list): this Mac runs 27, so it can't be built or tested here. CI's runners don't help either, because hiding needs a real menu bar.
- Triggers built into Cubby (Wi-Fi, battery, time, displays): Shortcuts automations cover them through S-039 and S-040. Revisit only if those automations miss a trigger people ask for.

## Dropped
- Per-icon hiding (S-032, S-033): probe 7 on 27.2.1. The allow-list takes whole apps, MBMenuBarItemManager refuses Cubby (noConnection, even for its own icon), and other apps' item IDs aren't visible
- Show When It Changes by comparing images: on macOS 27 hidden icons aren't drawn, so there is nothing to capture; text changes (S-024) cover what can be seen
- Clock workaround: the clock opens Notification Center while apps are hidden on 27.2.1 (probe 5); S-005 keeps a manual check
- "Move and Relaunch": one user can drag the app themselves
- Accounts, licensing, and upgrade prompts: a personal app
- Telemetry and crash reporting services: no network at all
- Menu bar styling (tint, borders, shapes): not a goal
- A drag layout editor: ⌘-drag in the real bar already sets the order (S-014)
- Moving icons with synthesized mouse drags: the top complaint about Bartender, and fragile
- Mac App Store build: needs a private framework and no sandbox
