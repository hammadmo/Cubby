# Contributing to Cubby

Thanks for helping! Bug reports, ideas, and pull requests are all welcome.

## Before you start

- **Bugs and ideas:** open an [issue](https://github.com/hammadmo/Cubby/issues/new/choose). Questions go in [Discussions](https://github.com/hammadmo/Cubby/discussions).
- **Bigger changes:** open an issue first, so we can agree on the approach before you spend time on it.
- **What macOS allows:** Cubby hides menu bar apps through macOS 27's private `MenuBarClientCore`, per app only. [docs/research/menu-bar-hiding.md](docs/research/menu-bar-hiding.md) records what works and what was tried and failed (for example, per-icon hiding). Read it before proposing a new hiding technique.

## Build and check

You need macOS 27 and Xcode with Swift 6.2 or later. Cubby is a Swift package; there's no Xcode project.

```bash
./build.sh            # build, sign, install to /Applications/Cubby.app
./build.sh --open     # same, then relaunch Cubby
swift test --scratch-path ~/Library/Developer/Cubby/test-build   # CubbyKit unit tests
tools/selftest.sh     # in-app self-test on sample data (never touches your real menu bar)
tools/snap.sh         # light and dark screenshots of every window in /tmp/Cubby-shots
tools/grid-lint.sh    # spacing on the 4 pt grid
```

Cubby has to run from `/Applications`, because macOS ignores its allow-list anywhere else. `build.sh` installs it there. Every push and pull request runs the unit tests, `tools/test-appcast.sh`, and `./build.sh` with `tools/check-app.sh` on GitHub's macOS 27 runner (`.github/workflows/ci.yml`). Run `tools/selftest.sh` yourself, because it needs Accessibility. A build signed with a new certificate needs Accessibility again: remove Cubby in System Settings › Privacy & Security › Accessibility, then add it back.

## How the code is organized

See [ARCHITECTURE.md](ARCHITECTURE.md). In short:

- `Sources/CubbyKit/`: rules with no UI (allow-lists, sections, search, sync merging), covered by unit tests.
- `Sources/MenuBarShim/`: the only code that touches private API, in Objective-C so exceptions are caught.
- `Sources/Cubby/`: the app. One folder per feature (`CubbyBar/`, `Settings/`, `System/`, `SelfTest/`).

## Pull requests

- **One change per pull request,** with a message that says what someone can now do ("Find an app by typing in the Cubby bar").
- **Logic needs a check:** a unit test in `Tests/CubbyKitTests/` for pure rules, or a self-test check in `Sources/Cubby/SelfTest/` (in the file for its milestone) for app behavior.
- **UI changes:** use Apple's controls and system colors, and include light and dark screenshots from `tools/snap.sh`.
- **Words:** follow [docs/GLOSSARY.md](docs/GLOSSARY.md). For example, it's "Hidden", never "collapsed"; "Cubby bar", never "dropdown".
- **Bug fixes:** add an entry to [docs/FIXLOG.md](docs/FIXLOG.md) ending with a `Rule:` line.
- **No new network access or telemetry.** Cubby only talks to GitHub (update checks) and iCloud (when the user turns sync on).

By contributing, you agree that your contributions are licensed under the [GPL-3.0](LICENSE), like the rest of Cubby, and you follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Releases (maintainer)

`tools/release.sh <version>` publishes a release from master: version, notarized build, tests, zip, tag, GitHub release, and the Homebrew cask. Release notes come from the matching section in [CHANGELOG.md](CHANGELOG.md). Run it with `--dry-run` first. It checks the app with `tools/check-app.sh` before and after publishing; if you change `tools/appcast.swift`, run `tools/test-appcast.sh`.
