# Installing Cubby

Cubby tucks menu bar icons away and brings them back with a click, a shortcut, or the Cubby bar under the menu bar.

**Needs macOS 27 or later.**

## Install

With Homebrew: `brew install --cask hammadmo/tap/cubby`, then continue at step 3.

1. Download `Cubby.zip` from the [latest release](https://github.com/hammadmo/Cubby/releases/latest) and unzip it.
2. Drag **Cubby** into your **Applications** folder (`/Applications`).
   - It must be `/Applications`, not the Applications folder inside your home folder: macOS only lets Cubby hide icons for apps there.
   - If you open Cubby from anywhere else, it offers to show itself in Finder so you can move it.
3. Open Cubby from Applications. It's notarized by Apple, so it opens without a warning.
4. When Cubby asks for **Accessibility**:
   1. Click **Open Accessibility Settings**.
   2. Turn on **Cubby**.
   3. The window closes by itself.

   Cubby uses Accessibility to see which apps have menu bar icons and to open their menus. It never moves your pointer and never records your screen.

Cubby lives in the menu bar as a chevron (‹ ›). It has no Dock icon.

## First steps

- **Choose what to hide.** Right-click the chevron and choose **Settings…** › **Apps**. Set each app to **Shown**, **Hidden**, or **Always Hidden**.
- **Show hidden apps.** Click the chevron to open the **Cubby bar**, then click an app to open its menu. You can also type to search the bar. Option-click the chevron to show every app.
- **Hide them again.** Click the chevron, or wait for **Hide again after** (Settings › Showing).
- **Shortcuts.** Settings › Shortcuts.
- **Profiles.** Settings › Profiles. A profile can also switch with a Focus: in System Settings › Focus, choose Add Filter › Cubby.

## Good to know

- macOS keeps its own icons visible (clock, Wi-Fi, Control Center).
- macOS hides apps per app, not per icon. An app with several icons hides or shows them together.
- An app installed outside `/Applications` hides whenever Cubby hides anything, even when it's set to Shown. Settings › Apps labels it.
- **Sync sections with iCloud** (Settings › General) keeps sections the same on your Macs signed in to the same Apple Account.
- **If Cubby quits or crashes,** every icon comes back.

## Uninstall

1. Right-click the chevron and choose **Quit Cubby**.
2. Move `/Applications/Cubby.app` to the Trash.
3. Optionally, remove Cubby from System Settings › Privacy & Security › Accessibility.

Its settings are in `~/Library/Application Support/Cubby/`.
