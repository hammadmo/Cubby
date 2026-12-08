# Cubby

A menu bar app for macOS 27 that hides other apps' menu bar icons and opens
them from the Cubby bar. It has no main window or Dock icon: just the chevron,
the Cubby bar, Settings, and the Allow Accessibility window. It keeps its state
in one JSON file and has no server. How hiding works, and what macOS 27 does and
doesn't allow, is in `docs/research/menu-bar-hiding.md`. Read it before touching
hiding.

## Layout

See `ARCHITECTURE.md` for the full map. In short:

- `Sources/Cubby/` the app (AppKit entry point, main actor by default).
  - `App.swift`: `AppDelegate` wires everything at launch.
  - `Models.swift`: `AppModel` and `Store` (the JSON file, `Store.url`).
  - `AppEnvironment.swift`: AppModel's system dependencies.
  - `CubbyBar/`, `Settings/`, `System/` (adapters for Accessibility, Carbon hotkeys, login items, Sparkle, and more), and `SelfTest/`.
- `Sources/CubbyKit/` rules with no UI (allow-lists, sections, search, sync merging, profiles). Tests in `Tests/CubbyKitTests/`.
- `Sources/MenuBarShim/` the only code that calls macOS 27's private `MenuBarClientCore`, in Objective-C so exceptions are caught.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, embeds Sparkle, signs, and installs `/Applications/Cubby.app`. Cubby only works from `/Applications`.
- `Icon/AppIcon.icon` the app icon, an Icon Composer file (JSON plus SVG layers). `build.sh` compiles it with `tools/make_icon.sh`; `tools/icon_review.sh` renders every look into one PNG.
- `tools/` the self-test, snapshots, grid checks, `release.sh`, `check-app.sh` (checks a built app: version, updater keys, Sparkle, signing, notarization; `build.sh` and `release.sh` run it), and `appcast.swift` (release notes and the update feed; `tools/test-appcast.sh` compares it with the published 1.2 feed in `tools/golden/`).
- `docs/` the brief, research, stories, glossary, fix log, install guide, and architecture reviews.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. The build shows warnings; fix them.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Cubby/test-build`.
- Self-test (the app's real model on sample apps and a fake hiding backend; your real menu bar is untouched): `tools/selftest.sh`. Exit 0 when every check passes. Add a check for every story with logic in `Sources/Cubby/SelfTest/`, in the file for its milestone (`SelfTest+Core`, `+Bar`, `+System`, `+M7`; start a new one for a new milestone).
- After every UI change, take snapshots with sample data and look at them: `tools/snap.sh`.
  - It writes `/tmp/Cubby-shots/<page>-light.png` and `-dark.png`, then quits. The pages are:
    - `settings-<tab>` for every Settings tab
    - `settings-apps-states` (the no-access and empty states)
    - `cubby-bar` and `cubby-bar-search`
    - `relaunch-sheet`, `permission`, and `wrong-folder`
  - `APP_SNAPSHOT_PAGES=settings-apps,cubby-bar tools/snap.sh` limits the pages.
  - For a new panel, sheet, or popover, add a capture to `Snapshot.swift`. Capture the window itself, not a screen region, which can include whatever is behind it.
- Snapshots, seed data, and the self-test refuse to run without `APP_STORE` in /tmp. In those runs Cubby never touches the real menu bar, login items, or icon spacing.
- Never test against the real state file, `~/Library/Application Support/Cubby/Cubby.json`.
- Then check the grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Cubby-shots/*-layout.json`. Both print PASS.
- CI (`.github/workflows/ci.yml`, runner `xcode-27`) runs the unit tests, `tools/test-appcast.sh`, and `./build.sh` plus `tools/check-app.sh` (ad hoc signed) on pushes and pull requests that change code, the build, or the release tools (docs-only changes don't start a run; `paths` in the workflow). It doesn't run the self-test or snapshots, and it doesn't notarize.
- A change is done when the build has no errors, the grid checks pass, and you looked at the light and dark snapshots.
- `./build.sh` replaces the installed app. If the user was on a notarized release, put it back afterwards (`release/Cubby.zip`).

## Design rules

- Use Apple's controls and system styles. Only the accent color is custom: `UI/Theme.swift` (`ThemeStore.defaultID`). People change it, and light or dark mode, in Settings > Appearance.
- Views use `.tint`, `Palette.accent`, `Palette.accentText` (accent-colored text), and `Palette.onAccent` (text on an accent fill). Never hard-code colors, radii, or durations in views.
- Compare accents: add `APP_ACCENT=<id>` to the snapshot command.
- Spacing comes from `Space` in `UI/Grid.swift`, on a 4 pt grid. Mark custom pages and cards with `.gridArea` and `.gridProbe`.
- Windows open calm: `.noInitialFocus()` on every window and sheet (no focus ring or selected text on open), `.fitsContent()` on sheets and Settings tabs (no scroll bar with nothing to scroll). System scroll bars. Both in `UI/WindowBehavior.swift`.
- Settings: one tab per topic, one file per page in `Sources/Cubby/Settings/` (`SettingsView.swift` holds the tabs and `SettingsTab`), one grouped Form per tab. Add a case to `SettingsTab` and a page file for a new tab.
- Window chrome (title bar, Settings tabs, menus, sheets) stays system. Buttons use system styles, like `.borderedProminent`.
- Colors: `.primary`, `.secondary`, `.tint`, and system colors. Never fixed grays or white for text.
- Every action can be reached from the chevron menu, Settings, or a shortcut (Cubby has no menu bar menus of its own).
- `Label` for icon and text pairs. SF Symbols for icons.
- `ContentUnavailableView` for empty states.
- Liquid Glass belongs to floating controls only, never to content.

## Skills

The bama plugin has a skill for each step: `mac-design` (design rules),
`design-system` (accent and tokens), `layout-grid`, `ux-design`,
`swift-swiftui`, `os-integrations`, `performance`, `build-and-verify`,
`test-mac-app`, `app-icon`, `user-stories`, and `improve-loop`. Use them.

## Git

- Commit after each working change, with a message that says what the user can now do.

## Signing and iCloud

- `Signing/` (not in git) holds the Developer ID provisioning profile for `com.idrmido.cubby`. When it's there, `build.sh` embeds it and signs with Developer ID, the hardened runtime, and `Cubby.entitlements` (iCloud key-value storage). Without it, `build.sh` signs with Apple Development and iCloud sync reports it's unavailable.
- Changing the signing identity resets Cubby's Accessibility permission once.
- `./build.sh --notarize` also notarizes with Apple and staples the ticket (keychain profile `cubby-notary`, or set `NOTARY_PROFILE`). First accepted 2026-11-29 with no issues; Gatekeeper reports "Notarized Developer ID". To share a build, zip the stapled app with `ditto -c -k --keepParent /Applications/Cubby.app Cubby.zip`.
- Releasing: write a `## <version>` section in CHANGELOG.md, commit it, then run `tools/release.sh <version>`. It sets the version, builds and notarizes, runs `tools/check-app.sh`, the unit tests and the self-test, zips, commits "Release <version>", tags, pushes, creates the GitHub release with the CHANGELOG notes, checks the published zip again with `tools/check-app.sh`, updates version and sha256 in hammadmo/homebrew-tap `Casks/cubby.rb`, and copies `Cubby.zip` and the install guide (`Cubby-README.md`) to `release/` (ignored by git). Try `--dry-run` first: it does everything locally without notarizing or publishing.
- Updates: Sparkle 2.10.1 (pinned in Package.swift). `build.sh` embeds Sparkle.framework in Contents/Frameworks and signs its parts inside out. The feed is the latest release's `appcast.xml`, which `tools/release.sh` writes with `tools/appcast.swift` and signs with the EdDSA private key in the login Keychain (Sparkle's `generate_keys`, public key in Info.plist.in as SUPublicEDKey). **Losing that key means existing installs can't accept updates**: keep an export (`generate_keys -x <file>`) in a password manager.
- Not for the Mac App Store: it needs the private MenuBarClientCore and Accessibility control of other apps, which App Review and the sandbox don't allow.
