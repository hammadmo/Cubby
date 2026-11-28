# Menu bar hiding and the dropdown bar

Research for Cubby. Done 2026-11-27.
[V] verified in a source, [K] from knowledge, [U] unverified, test first.

Question: how do Ice, Hidden Bar, and Bartender hide menu bar items and draw a dropdown bar, and what works on this Mac? Decision it informs: Cubby's hiding engine, Cubby bar design, and version-one features.

## This Mac (probed 2026-11-27)
- macOS **27.2.1** (build 26B131), not 26. [V] `sw_vers`
- `MenuBarClient.framework` and `MenuBarClientCore.framework` exist in PrivateFrameworks. [V] `ls`
- `CGWindowListCopyWindowInfo` returns **0** windows at status level (25). This fits reports that macOS 27 draws the bar as one window. Needs a re-check with Screen Recording granted. [U]
- macOS 27 adds its own item, "Show Hidden Menu Bar Items" (owned by `com.apple.MenuBarAgent`), next to the notch. On this Mac, 13 of 20 app items sit left of the notch. [V] AX probe

## Probe results (2026-11-27, `probes/CubbyProbe`)
The probe is a bundled Obj-C app, signed with the Apple Development identity and installed to `~/Applications`. Run it with `open -W ~/Applications/CubbyProbe.app --args <mode> <log>`.

| # | Probe | Result |
| --- | --- | --- |
| 1 | `MBAssessmentModeAssertion` from our own signed app | **Pass.** `activate` returns ok in 2–4 ms. Every app item hides, leaving Wi-Fi, Control Center, and the clock. `invalidate`, or quitting the app, restores the bar. [V] screenshots |
| 2 | Allow one app for a moment, then AXPress it | **Pass.** The item gets a new on-screen frame within about 100 ms of the new allow-list. AXPress opened Tailscale's real menu with no cursor movement. [V] |
| 3 | `NSStatusItemSpacing` on 27 | **Pass.** With spacing and selection padding set to 2, a newly launched item shrinks from 38 to 24 pt. It applies only to apps launched afterwards. The defaults were restored after the test. [V] |
| 5 | Clock while hidden (manual, user clicked) | **Pass.** Notification Center opens from the clock while every app is hidden on 27.2.1. Hidden Bar's clock workaround (#410) is not needed here. [V] user test |
| 6 | Mic capsule while hidden (manual, Voice Memos/dictation) | **Fail.** The capsule naming the app that uses the mic disappears, leaving only the dot in the screen corner. Cubby must show all apps when capture starts (S-013). [V] user test |
| 4 | Detect changes in hidden items | **Partial pass.** With Accessibility only (no Screen Recording), AX attributes of *hidden* items keep updating: a system stats app's CPU and network descriptions changed 9 times in 8 s. Image comparison was not tested because Cubby avoids Screen Recording. [V] |

Gotchas found:
- This Mac has **no notch** (1680×1050, zero top inset). Icons "under the notch" were really pushed behind the front app's menus on a crowded bar. Cubby checks both the notch and the front app's menus before pressing. [V] 2026-11-27
- While Cubby holds a list, macOS 27 removes hidden apps' icons from Accessibility (probe 4 had seen stale ones). Cubby decides "running" from NSWorkspace, not from icons. [V] 2026-11-27
- Cubby can't always read its own chevron through Accessibility. The status item's own window frame is right on 27 and places the Cubby bar. [V] 2026-11-27
- AXPress on a menu extra **blocks until its menu closes**. A 0.25 s timeout returns `-25204` (cannot complete) even though the menu opened. Call it off the main thread and ignore that error.
- The Accessibility grant survived a rebuild because the signing identity stayed the same. Always sign dev builds with the same identity.
- System stats apps (like iStat Menus) change every second, so show-on-update needs a per-app opt-in plus a cooldown (Thaw uses 45 s).
- **The app must run from `/Applications`.** `~/Applications` does **not** count. On 27.2.1, a battery app in `~/Applications` was hidden although it was allowed, and Cubby in `~/Applications` hid its own chevron. Probe 1 only looked like a pass because the probe's own icon sat outside the cropped screenshot. [V] 2026-11-27 (M1 build)

## Findings

### Hiding
- **macOS ≤26.** Ice and Hidden Bar hide items with an expanding divider `NSStatusItem` (length 0 to 10,000) that pushes items off screen. On macOS 26 this needs a private AutoLayout constraint hack. [V](https://github.com/jordanbaird/Ice/blob/main/Ice/MenuBar/ControlItem/ControlItem.swift)
- **macOS 27 drops the spacer trick.** An item at least half the screen wide is dropped from the bar, and spacers get logged as "unsupported status item". [U](https://github.com/jordanbaird/Ice/issues/954)
- **Hidden Bar picks its engine by OS version.** [V](https://github.com/dwarvesf/hidden/blob/develop/hidden/Features/StatusBar/Engine/MenuBarEngineFactory.swift)
  - Up to macOS 26 it uses the length engine, the spacer trick above.
  - On macOS 27 it uses `NativeVisibilityEngine`. This loads private `MenuBarClientCore` with dlopen and uses its `MBAssessmentModeConfiguration/Assertion` classes. It holds an allow-list of bundle ids, and the system hides and reflows everything else. [V](https://github.com/dwarvesf/hidden/blob/develop/hidden/Features/StatusBar/Engine/Native/HBNativeVisibilityShim.m)
  - Limits of that engine: [V](https://github.com/dwarvesf/hidden/blob/develop/hidden/Features/StatusBar/Engine/NativeVisibilityEngine.swift)
    - Hiding is per app, not per item.
    - System items always stay visible.
    - The clock stops opening Notification Center.
    - The mic/camera capsule gets hidden.
    - It can't run in the App Store sandbox.
- **Bartender 7 runs on macOS 27 only.** [V](https://www.macbartender.com/goldengate/releases/)
  - It "no longer touches your mouse" and can work without Screen Recording.
  - Apps with several items still share one visibility setting.

### Finding and moving items
- Ice enumerates items with private CGS window-list calls. [V](https://github.com/jordanbaird/Ice/blob/main/Ice/Bridging/Shims/Private.swift)
- On macOS 26, Control Center owns every item window, so Ice maps windows to apps by matching frames against AX `AXExtrasMenuBar` children. [V](https://github.com/jordanbaird/Ice/blob/macos-26/MenuBarItemService/SourcePIDCache.swift)
- Ice moves items with synthesized ⌘-drag CGEvents, hiding and warping the cursor. It is flaky on macOS 26 (#344). [V](https://github.com/jordanbaird/Ice/blob/main/Ice/MenuBar/MenuBarItems/MenuBarItemManager.swift)
- Bartender 6's cursor hijacking and ghost clicks come from this same approach. [V](https://heise.de/-11167978)

### Dropdown bar
| | Capture | Click | Panel |
| --- | --- | --- | --- |
| Ice | `CGWindowListCreateImage` (deprecated), poll ≥3 s [V](https://github.com/jordanbaird/Ice/blob/main/Ice/Utilities/ScreenCapture.swift) | moves the item to the visible bar, then posts a CGEvent click | `NSPanel`, `.mainMenu + 1`, non-activating [V](https://github.com/jordanbaird/Ice/blob/main/Ice/UI/IceBar/IceBar.swift) |
| Thaw | ScreenCaptureKit in an XPC helper with 5 s timeouts, which restarts itself after 1,800 captures [V](https://github.com/thaw-app/Thaw) | reveals the item in place, then AXPress (a CGEvent click for right-click) | `NSPanel` + `NSGlassEffectView` |
| Bartender 7 | can skip Screen Recording and fall back to app icons [V](https://www.macbartender.com/goldengate/releases/) | unknown | unknown |

- **Show on update (Thaw).** Each capture is compared with a per-item baseline image. Only hidden items are revealed, with a 45 s cooldown, and the check reuses the existing capture stream. [V](https://github.com/thaw-app/Thaw) Ice has no such feature. [V]
- **On macOS 27, hidden apps' items are removed from the bar**, so there is no image to capture or compare. Show-on-update and real icon images in the Cubby bar may be impossible there. [U]

## Likes and dislikes
| App | People like | People dislike | Sources |
| --- | --- | --- | --- |
| Bartender 6/7 | most features; frequent updates; not a subscription | 2024 sale and trust; lag on Tahoe; cursor hijack and ghost clicks; re-indexing and lost layout; Screen Recording indicator stays on | [macrumors](https://www.macrumors.com/2024/06/04/bartender-mac-app-new-owner/), [tidbits](https://talk.tidbits.com/t/32061), [heise](https://heise.de/-11167978) |
| Ice | free and open source; lighter than Bartender; Ice Bar works around the notch | broken on Tahoe; crashes; stalled since Sept 2025; needs Screen Recording | [#711](https://github.com/jordanbaird/Ice/issues/711), [#665](https://github.com/jordanbaird/Ice/issues/665), [#709](https://github.com/jordanbaird/Ice/issues/709) |
| Hidden Bar | free; simple and light; works on 26 and 27 | hidden icons behind the notch can't be revealed; no reorder or search | [#259](https://github.com/dwarvesf/hidden/issues/259) |
| Barbee | stable; $12.99 lifetime; Liquid Glass | Screen Recording indicator; privileged helper; confusing setup | [App Store](https://apps.apple.com/app/id1548711022) |
| Thaw | maintained Ice fork; reliable; free | some bugs on Tahoe; private SkyLight API | [Thaw #427](https://github.com/orgs/thaw-app/discussions/427) |

Patterns:
- **Must have:** a notch overflow bar, an always-hidden section, and low CPU.
- **Our chance to do better:**
  - Never move the cursor.
  - Never re-index or lose the layout.
  - Don't need Screen Recording, or ask for it only for one optional feature, with a plain reason.
  - No telemetry.

## Feature matrix
| Feature | Bartender | Thaw | Ice | Hidden Bar | Version one? |
| --- | --- | --- | --- | --- | --- |
| Hidden section | ✓ | ✓ | ✓ | ✓ | yes |
| Always-hidden section | ✓ | ✓ | ✓ | ✓ | yes |
| Click to reveal | ✓ | ✓ | ✓ | ✓ | yes |
| Hotkey to reveal | ✓ | ✓ | ✓ | ✓ | yes |
| Auto-rehide | ✓ | ✓ | ✓ | ✓ | yes |
| Notch overflow / dropdown bar | ✓ | ✓ | ✓ | – | yes (app icons on 27) |
| Arrange by ⌘-drag in the real bar | ✓ | ✓ | ✓ | ✓ | yes |
| Layout editor in Settings | ✓ | ✓ | ✓ | – | no (a per-app checklist on 27) |
| Show on update | ✓ | ✓ | – | – | not on 27 [U] |
| Icon spacing | ✓ | ✓ | beta | – | probe first [U] |
| Search | ✓ | ✓ | ✓ | – | no |
| Profiles / triggers | ✓ | ✓ | – | – | no |
| Bar styling | ✓ | ✓ | ✓ | – | no |
| Works without Screen Recording | ✓ | partial | – | ✓ | yes |

## Decisions
1. **Target macOS 27 only, with one engine:** the `MenuBarClientCore` allow-list, the same as Hidden Bar's `NativeVisibilityEngine`. The Mac is on 27.2.1, the frameworks exist, and the spacer and window-list tricks fail there. [V] Confirmed by probe 1.
2. **Hiding works per app, not per item.** That is the engine's limit on 27. [V] Settings shows a checklist of apps, each set to Shown, Hidden, or Always hidden.
3. **Never move the cursor or post drag events.** Moving items is Bartender's top complaint, and Bartender 7 stopped doing it. [V]
4. **The Cubby bar shows app icons** from `NSWorkspace`, not screenshots, so it needs no Screen Recording. [V] Clicking an icon allow-lists that app for a moment, then presses its item with AXPress. Confirmed by probe 2 (about 100 ms). [V]
5. **Show on update stays in version one, built on Accessibility, not images.** An AX observer or a slow poll watches the title and description of hidden items. It is opt-in per app, with a cooldown, and needs no Screen Recording. Confirmed by probe 4. [V] Icons that change only in pixels (no text) can't be detected; that is an accepted gap.
6. **Icon spacing stays in version one.** Cubby writes `NSStatusItemSpacing` and `NSStatusItemSelectionPadding` and offers to relaunch the affected apps. Confirmed by probe 3. [V]
7. **Distribution:** a direct build, not the App Store, because of the private framework and no sandbox. Expect breakage on OS updates, so keep the engine behind one protocol. [V]

## Open questions
- Shown apps installed outside /Applications (apps in ~/Applications, dev builds) hide whenever Cubby hides. Settings labels them. Is there a way to keep them? [U]
- The engine is default-deny: any app missing from the allow-list is hidden, including apps Cubby has never seen. The allow-list must include every running app with no rule. [V] probe 1
- Can the mic/camera capsule be kept with a system item id instead of showing all apps? [U]
- Does the assertion survive sleep/wake, display changes, or a MenuBarAgent restart? [U] (S-011)
- Does the ⌘-drag order survive hide and show? [U] (S-014)
- Should the Cubby bar replace macOS 27's own "Show Hidden Menu Bar Items" button, or sit alongside it? [U]
- Does an ad-hoc-signed build also work? Only the Apple Development signature was tested. [U]

## Probes for M7 (planned 2026-11-27)
The framework's own classes (listed with the ObjC runtime, `class_getImageName` on `MBAssessmentModeConfiguration`):
- `MBAssessmentModeConfiguration` only has `initWithAllowedSystemItems:allowedBundleIdentifiers:` and `initWithUnrestrictedMenuBarItems`, so the allow-list can't name single icons. [V]
- `MBMenuBarItemManager` has `setItems:`, `setItemWithID:isHighlighted:`, `setGloballyHidden:`, `requestMenuBarVisibility:lockToken:`, and `startMenuTrackingForItemID:`. [V] Whether a non-Apple app may call it is unknown. [U]
- `MenuBarItemClientSession` has `triggerActionForItemID:source:eventLocation:contextIDs:completionHandler:` and `closeMenuForItemID:source:`. [V] It might open a hidden app's menu with no icon shown. [U]
- `MBHideAttachedAVModuleAssertion` exists and may relate to the mic/camera capsule hidden in probe 6. [U]

- Probe 8 (Later): does `triggerActionForItemID…` open a hidden item's menu from Cubby? Unlikely, given probe 7: `MenuBarItemClientSession` looks like the receiving end inside each app (`layoutDidUpdateWithFrames:`, `menuTrackingSessionDidBegin`), not a way to call other apps.

### Probe 7 result (2026-11-28): **fail**. Per-icon hiding isn't possible on 27.2.1.
- `MBMenuBarItemManager` is the side that draws the whole menu bar. It has no per-item hide: `setItems:` replaces every item and `setGloballyHidden:` hides the whole bar. [V] runtime method list
- Every call from a signed app, run from `~/Applications` or `/Applications`, fails with `MenuBarItemClientSessionError.noConnection`. That includes highlighting the app's *own* icon by its real ID, and a made-up ID. Only the menu bar's host can connect. [V] CubbyProbe `highlight`
- Item IDs are random per-icon scene UUIDs (`NSSceneStatusItem._sceneIdentifier`, e.g. `ED39337E-…`). Other apps' icons don't expose them through Accessibility: there is no AXIdentifier, only role, frame, title, and AXPress. [V] CubbyProbe `attrs`, `ownid`
- `setItems:` and `setGloballyHidden:` weren't called, since they could wipe or hide the whole menu bar.

## Reading the Focus (S-036, 2026-11-28)
- `INFocusStatusCenter`: authorization was granted (status 3), but `isFocused` stayed `0` for a minute while Do Not Disturb was turned on and off. macOS only shares Focus status with apps the user allows per Focus ("Share Focus Status"), which is aimed at messaging apps. It isn't usable for Cubby. [V] CubbyProbe `focus`
- The Focus database (`~/Library/DoNotDisturb/DB`): "Operation not permitted" without Full Disk Access. Rejected. [V]
- **Focus Filter (App Intents `SetFocusFilterIntent`)**: the user adds Cubby's filter to a Focus and picks a profile. macOS calls `perform()` with that profile when the Focus starts, and with none when it ends. [K]
  - SwiftPM writes the compiler's `.swiftconstvalues` but not `Metadata.appintents`.
  - `build.sh` runs `xcrun appintentsmetadataprocessor` itself, so Cubby stays a Swift package (no Xcode project). [V] metadata lists CubbyFocusFilter and ProfileEntity
  - System Settings lists Cubby's filter from this direct build, and Do Not Disturb on and off switched profiles both ways. [V] 2026-11-28
