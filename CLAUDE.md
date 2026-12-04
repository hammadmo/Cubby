# Cubby

A native macOS app in SwiftUI. It runs on this Mac only, with a local
SwiftData database and no server.

## Layout

- `Sources/Cubby/` the app. `App.swift` has the window, menus, and the database location.
- `Sources/CubbyKit/` rules and data logic with no SwiftUI. Tests in `Tests/CubbyKitTests/`.
- `Package.swift` a Swift package. There is no Xcode project.
- `build.sh` builds, signs, and installs `/Applications/Cubby.app`.
- `Icon/AppIcon.icon` the app icon, an Icon Composer file (JSON plus SVG layers). `build.sh` compiles it with `tools/make_icon.sh`; `tools/icon_review.sh` renders every look into one PNG.
- `docs/` the brief, the screen index, and the user stories, when they exist.

## Build and check

- Build and install: `./build.sh`. Add `--open` to restart the app with the new build. The build shows warnings; fix them.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Cubby/test-build`.
- Self-test (the app's real functions on a /tmp store): `tools/selftest.sh`. Exit 0 when every check passes. Add a check for every story with logic in `Sources/Cubby/SelfTest/`, in the file for its milestone (`SelfTest+Core`, `+Bar`, `+System`, `+M7`; start a new one for a new milestone).
- After every UI change, take snapshots with sample data and look at them: `tools/snap.sh`.
  It writes `/tmp/Cubby-shots/<page>-light.png` and `-dark.png` for every sidebar page, and `settings-<tab>-light.png` and `-dark.png` for every Settings tab, then quits. `APP_SNAPSHOT_PAGES=all,settings tools/snap.sh` limits the pages.
  For a panel, sheet, or popover, add a capture to `Snapshot.swift` like the Settings loop.
- Snapshots, seed data, and the self-test refuse to run without `APP_STORE` in /tmp.
- Never test against the real database in `~/Library/Application Support/Cubby/`.
- Then check the grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Cubby-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors, the grid checks pass, and you looked at the light and dark snapshots.

## Design rules

- Use Apple's controls and system styles. Only the accent color is custom: `UI/Theme.swift` (`ThemeStore.defaultID`). People change it, and light or dark mode, in Settings > Appearance.
- Views use `.tint`, `Palette.accent`, `Palette.accentText` (accent-colored text), and `Palette.onAccent` (text on an accent fill). Never hard-code colors, radii, or durations in views.
- Compare accents: add `APP_ACCENT=<id>` to the snapshot command.
- Spacing comes from `Space` in `UI/Grid.swift`, on a 4 pt grid. Mark custom pages and cards with `.gridArea` and `.gridProbe`.
- Windows open calm: `.noInitialFocus()` on every window and sheet (no focus ring or selected text on open), `.fitsContent()` on sheets and Settings tabs (no scroll bar with nothing to scroll). System scroll bars. Both in `UI/WindowBehavior.swift`.
- Settings: one tab per topic, one file per page in `Sources/Cubby/Settings/` (`SettingsView.swift` holds the tabs and `SettingsTab`), one grouped Form per tab. Add a case to `SettingsTab` and a page file for a new tab.
- Window chrome (title bar, toolbar, sidebar, menus, sheets) stays system. Buttons use system styles, like `.borderedProminent`.
- Colors: `.primary`, `.secondary`, `.tint`, and system colors. Never fixed grays or white for text.
- Every action has a menu bar item and a keyboard shortcut.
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
- Releasing: write a `## <version>` section in CHANGELOG.md, commit it, then run `tools/release.sh <version>`. It sets the version, builds and notarizes, runs the unit tests and the self-test, zips, commits "Release <version>", tags, pushes, creates the GitHub release with the CHANGELOG notes, updates version and sha256 in hammadmo/homebrew-tap `Casks/cubby.rb`, and copies `Cubby.zip` and the install guide (`Cubby-README.md`) to `release/` (ignored by git). Try `--dry-run` first: it does everything locally without notarizing or publishing.
- Updates: Sparkle 2.10.1 (pinned in Package.swift). `build.sh` embeds Sparkle.framework in Contents/Frameworks and signs its parts inside out. The feed is the latest release's `appcast.xml`, which `tools/release.sh` writes and signs with the EdDSA private key in the login Keychain (Sparkle's `generate_keys`, public key in Info.plist.in as SUPublicEDKey). **Losing that key means existing installs can't accept updates**: keep an export (`generate_keys -x <file>`) in a password manager.
- Not for the Mac App Store: it needs the private MenuBarClientCore and Accessibility control of other apps, which App Review and the sandbox don't allow.
