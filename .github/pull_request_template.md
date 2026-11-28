## What this changes

<!-- What can someone do now that they couldn't before, or what bug is fixed? Link the story (docs/STORIES.md) or issue. -->

## How it was checked

- [ ] `./build.sh` builds with no warnings
- [ ] `swift test --scratch-path ~/Library/Developer/Cubby/test-build` passes
- [ ] `tools/selftest.sh` passes (and new logic has a check in `Sources/Cubby/SelfTest/`)
- [ ] For UI changes: `tools/snap.sh` light and dark screenshots look right, and `tools/grid-lint.sh` passes
- [ ] Tried on macOS 27 (version: )
