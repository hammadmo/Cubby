<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Cubby icon">
</p>

<h1 align="center">Cubby</h1>

<p align="center">
  A lightweight menu bar organizer for macOS 27. Tuck noisy menu bar apps away, and bring them back with a click, a shortcut, or a search.
</p>

<p align="center">
  <a href="https://github.com/hammadmo/Cubby/releases/latest"><img alt="Download" src="https://img.shields.io/github/v/release/hammadmo/Cubby?label=download"></a>
  <a href="https://github.com/hammadmo/Cubby/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/hammadmo/Cubby/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 27 or later" src="https://img.shields.io/badge/macOS-27%2B-blue">
  <img alt="Notarized by Apple" src="https://img.shields.io/badge/notarized-Developer%20ID-success">
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-lightgrey"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-apps-dark.png">
    <img src="docs/images/settings-apps-light.png" width="560" alt="Cubby Settings, Apps page: apps sorted into Shown, Hidden, and Always Hidden">
  </picture>
</p>

## Features

- **Three sections.** Put each app in **Shown**, **Hidden**, or **Always Hidden** in Settings, or ⌘-drag its icon past Cubby's chevron while apps are showing.
- **The Cubby bar.** A glass strip under the menu bar lists your hidden apps. Click one to open its real menu without moving your pointer, even when a crowded menu bar or the notch would cover its icon.
- **Search.** Start typing in the Cubby bar to find any menu bar app, Shown ones included, and press Return to open it.
- **Keyboard shortcuts.** One shortcut shows or hides hidden apps, another opens the Cubby bar, and ← → Return work inside it. They work from any app, even in full screen.
- **Comes back when you want it.** Rest the pointer on the menu bar to show hidden apps, and they leave again after a delay you choose.
- **Show When It Changes.** A hidden app shows for a few seconds when its icon text changes, like a count or a status.
- **Mic and camera aware.** When an app starts using the microphone or camera, Cubby shows every app so macOS's indicator is visible, and hides them again when it stops.
- **Profiles.** Save how your apps are sorted (Work, Presenting…), switch from the chevron menu, or switch automatically with a Focus.
- **iCloud sync.** Optionally keep sections the same on every Mac signed in to your Apple Account.
- **Icon spacing.** Tighter spacing between menu bar icons fits more of them.
- **Updates itself.** Signed, notarized updates through Sparkle, installed only when you agree. Or check from the chevron menu.
- **Light.** About 0.1% CPU while idle, no Screen Recording, and no telemetry.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-showing-dark.png">
    <img src="docs/images/settings-showing-light.png" width="420" alt="Cubby Settings, Showing page">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-profiles-dark.png">
    <img src="docs/images/settings-profiles-light.png" width="420" alt="Cubby Settings, Profiles page">
  </picture>
</p>

## Install

### Homebrew

```bash
brew install --cask hammadmo/tap/cubby
```

Homebrew installs Cubby in `/Applications`, where it has to be. Then open Cubby and allow **Accessibility** when it asks.

### Manually

1. Download **Cubby.zip** from the [latest release](https://github.com/hammadmo/Cubby/releases/latest) and unzip it.
2. Move **Cubby** into `/Applications`. It must be the main Applications folder: macOS only lets Cubby hide icons for apps there.
3. Open Cubby. It's notarized by Apple, so it opens without a warning.
4. Allow **Accessibility** when Cubby asks. It uses Accessibility to see which apps have menu bar icons and to open their menus.

Cubby appears in the menu bar as a chevron. Right-click it for Settings.

Step-by-step instructions and first steps: [docs/INSTALL.md](docs/INSTALL.md).

### Uninstall

Right-click the chevron › **Quit Cubby** (every icon comes back), then move `/Applications/Cubby.app` to the Trash. Settings are in `~/Library/Application Support/Cubby/`.

## How it works

macOS 27 draws the menu bar itself, which broke the tricks older menu bar managers relied on: wide spacer items, per-icon windows, and simulated ⌘-drags. Cubby uses the system's own allow-list instead, through the private `MenuBarClientCore` framework that macOS uses for exam mode. Cubby tells macOS which apps stay visible, and macOS hides and reflows the rest.

That has some consequences:
- Hiding works **per app**. An app with several icons hides them together.
- macOS's own icons (clock, Wi-Fi, Control Center) always stay visible.
- Apps outside `/Applications` are hidden whenever Cubby hides anything. Settings labels them.
- Because it uses a private framework and Accessibility, Cubby can't be on the Mac App Store, and a macOS update could break it. All private calls are in one Objective-C file ([`MenuBarShim`](Sources/MenuBarShim/MenuBarShim.m)), which catches errors so that a change in macOS turns into "unable to hide" instead of a crash.

The research behind these choices, including the probes run on macOS 27.2.1, is in [docs/research/menu-bar-hiding.md](docs/research/menu-bar-hiding.md).

## FAQ

**Why only macOS 27?**
macOS 27 draws the menu bar in one place and dropped the tricks earlier managers used. Cubby is built for how macOS 27 works and is tested on 27.2.1. Supporting macOS 26 would need a second, different engine.

**Why does an app with several icons hide all of them?**
macOS 27 hides menu bar items per app. Cubby tested the private item-level interfaces, and macOS refuses them to apps like Cubby ([details](docs/research/menu-bar-hiding.md)). Bartender 7 has the same limit.

**Why must Cubby be in `/Applications`?**
macOS only applies the visibility list to apps in `/Applications`. That also means another app installed somewhere else, like `~/Applications` or a build folder, hides whenever Cubby hides anything, even when it's set to Shown. Settings › Apps labels those apps.

**Why does Cubby need Accessibility? Is that safe?**
Accessibility lets Cubby see which apps have menu bar icons and open their menus from the Cubby bar. Cubby never moves your pointer and doesn't use Screen Recording. Its only network use is checking GitHub for updates and the optional iCloud sync. The code is all here; see [SECURITY.md](SECURITY.md).

**Can I click the clock while apps are hidden?**
Yes. Notification Center still opens. When an app uses the microphone or camera, Cubby shows every app so macOS's indicator naming that app is visible.

**Why isn't it on the Mac App Store?**
It needs a private macOS framework and Accessibility control of other apps, which App Review and the sandbox don't allow. Every release is signed with Developer ID and notarized by Apple instead.

**Something broke after a macOS update.**
Cubby checks that the private framework still works before using it. If it doesn't, the chevron shows a warning and Cubby hides nothing. Please [open an issue](https://github.com/hammadmo/Cubby/issues/new/choose) with your macOS version.

## How Cubby compares

Cubby does one thing: organizes menu bar apps on macOS 27, with as little as possible in the way.

- **Free and open source** (GPL-3.0), signed and notarized.
- **No Screen Recording.** The Cubby bar shows app icons, and changes are read through Accessibility, so there's no recording indicator.
- **Doesn't move your pointer.** Apps open from the Cubby bar through Accessibility, without simulated clicks or drags.
- **Light:** about 0.1% CPU when idle.
- **Not included:** menu bar styling (tints, borders), triggers other than Focus, and hiding single icons within an app. If you need those, Bartender is the most complete commercial option.

## Build from source

Requires macOS 27 and Xcode with Swift 6.2 or later. Cubby is a Swift package, with no Xcode project.

```bash
./build.sh            # build, sign, and install to /Applications/Cubby.app
./build.sh --open     # same, then relaunch Cubby
swift test --scratch-path ~/Library/Developer/Cubby/test-build   # unit tests (CubbyKit)
tools/selftest.sh     # in-app self-test on sample data; never touches your menu bar
tools/snap.sh         # light and dark screenshots of every window into /tmp/Cubby-shots
```

`build.sh` signs with your Apple Development certificate, or ad hoc without one. iCloud sync and notarization need a Developer ID provisioning profile in `Signing/`; see [CLAUDE.md](CLAUDE.md).

More for contributors:
- [CONTRIBUTING.md](CONTRIBUTING.md): how to build, test, and send a pull request
- [ARCHITECTURE.md](ARCHITECTURE.md): the project layout
- [docs/STORIES.md](docs/STORIES.md): user stories and their status
- [docs/FIXLOG.md](docs/FIXLOG.md): bugs fixed and the rules they taught
- [CHANGELOG.md](CHANGELOG.md): what changed in each release

## Privacy

Cubby keeps its settings in `~/Library/Application Support/Cubby/`. It doesn't record your screen or collect analytics. It connects to two places only:
- **GitHub:** to check for updates (the release feed) if you allow automatic checks or choose Check for Updates….
- **iCloud key-value storage:** only when you turn on Sync sections with iCloud.

## Acknowledgements

- [Hidden Bar](https://github.com/dwarvesf/hidden) (MIT) found that macOS 27's `MenuBarClientCore` can hide menu bar apps from an allow-list. Cubby's `MenuBarShim` follows that approach.
- [Ice](https://github.com/jordanbaird/Ice) and [Thaw](https://github.com/thaw-app/Thaw) showed what a great open-source menu bar manager looks like. Their source and issue trackers informed Cubby's research.

## License

Cubby is free software under the [GNU General Public License v3.0](LICENSE). You may use, study, change, and share it. If you distribute a changed version, it must stay under the GPL with its source available.
