# Changelog

All notable changes to Cubby. Versions follow the build shown at the bottom of Settings › General.

## 1.3 (2026-12-08)

More dependable showing and hiding, and a stricter release check.

- **A call ending hides only what the call showed.** If you Option-click to show every app during a call or while the camera is on, your apps now stay showing when the call ends. Before, the end of the call hid them.
- Every way to show hidden apps (a click, Option-click, the shortcut, hover, the microphone or camera, and launching) now follows the same rules for when the apps go away again, so none of them can leave apps stuck showing.
- Behind the scenes, every build and every release goes through one checker for the version, the updater settings, Sparkle, the signature, and notarization. It checks the published download again before Homebrew gets the new version.

## 1.2 (2026-12-08)

The first update that Cubby 1.1.1 installs by itself.

- **Cubby works the same as in 1.1.1.** If you have 1.1.1, choose **Check for Updates…** in the chevron menu (or wait for the automatic check) to get this version without downloading anything.
- Behind the scenes, every release now leaves a local copy of the zip and the install guide, and checks that the updater settings are in the app before publishing.

## 1.1.1 (2026-11-30)

Fixes automatic updates, which didn't start in 1.1.

- **Automatic updates now work.** 1.1 was missing the update settings, so Check for Updates… never appeared. If you have 1.1, install this version yourself once (download it, or `brew upgrade --cask hammadmo/tap/cubby`). From 1.1.1 on, Cubby updates itself.

## 1.1 (2026-11-29)

Cubby now keeps itself up to date.

- **Automatic updates** with Sparkle. Cubby checks its GitHub releases and offers new versions, and installs one only when you agree. Every update is signed and notarized.
- **Check for Updates…** in the chevron menu and in Settings › General, plus a switch for automatic checks.
- If you're on 1.0 or 1.0.1, install this version yourself (download it, or `brew upgrade --cask hammadmo/tap/cubby`). From 1.1 on, Cubby updates itself.

## 1.0.1 (2026-11-29)

Cubby works the same as in 1.0. This release adds new ways to install it and to get involved.

- Install with Homebrew: `brew install --cask hammadmo/tap/cubby`.
- A front-page README with screenshots, an FAQ, and how Cubby compares.
- Issue forms for bugs and ideas, Discussions, and private security reports.
- Contributing guide, code of conduct, and this changelog.
- Each release is now built, notarized, tested, and published with one script, so the download, the release, and the Homebrew cask always match.

## 1.0 (2026-11-29)

The first public release, for macOS 27.

- Hide menu bar apps in three sections: Shown, Hidden, and Always Hidden. Sort them in Settings or by ⌘-dragging past the chevron.
- The Cubby bar: a glass strip under the menu bar that opens a hidden app's real menu without moving the pointer, even next to the notch or behind a long app menu.
- Search in the Cubby bar, Shown apps included.
- Global shortcuts; ← → Return in the Cubby bar.
- Show hidden apps by hovering over the menu bar, and Hide again after a delay.
- Show When It Changes: a hidden app shows for a few seconds when its icon text changes.
- Shows every app while the microphone or camera is in use, and hides them again afterwards.
- Profiles, switched from the chevron menu or with a Focus (Focus Filter).
- Sync sections with iCloud.
- Icon spacing: Default, Compact, Tight, with an offer to relaunch affected apps.
- Open at login. Signed with Developer ID and notarized.
