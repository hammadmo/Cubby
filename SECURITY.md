# Security

Cubby asks for Accessibility and uses a private macOS framework, so security reports matter.

## Reporting a problem

Please **don't open a public issue** for a security problem. Report it privately instead: [Security › Report a vulnerability](https://github.com/hammadmo/Cubby/security/advisories/new).

Include the Cubby version (bottom of Settings › General), your macOS version, and how to reproduce it. You'll get an answer as soon as possible. Once a fix is out, the report can be published with credit to you, if you'd like.

## Supported versions

Only the [latest release](https://github.com/hammadmo/Cubby/releases/latest) gets fixes.

## What Cubby does with its access

- **Accessibility:** reads which apps have menu bar icons, their positions, and their titles, and presses an icon when you open it from the Cubby bar. It never moves the pointer.
- **Screen Recording:** not used.
- **Network:** GitHub, to check for updates (Sparkle reads the latest release's `appcast.xml`), and iCloud key-value storage, only when Sync sections with iCloud is on. No analytics or telemetry.
- **Updates:** every update is checked against Cubby's EdDSA public key (`SUPublicEDKey`) and must be signed with Developer ID and notarized. Cubby installs it only after you agree.
- **Data:** settings in `~/Library/Application Support/Cubby/Cubby.json`.
- **Releases:** signed with Developer ID and notarized by Apple.
