# Fix log

## 2026-11-28 Hover-shown apps never hid, and hover cost 3–4% CPU
- Symptom: with Show when hovering on, apps came back but stayed after the pointer left. In a later measurement, Cubby used 3.3 to 4.3% CPU while the mouse moved.
- Cause: Cubby watched the pointer with global and local mouseMoved monitors. While Cubby is the front app (Settings open), macOS sends it no moves over other apps' windows, so the pointer leaving went unseen. The monitors also woke Cubby on every pointer move anywhere on screen.
- Fix: sample `NSEvent.mouseLocation` 5 times a second (0.05 s slack) only while the option is on, and report only zone changes. 0.1% CPU, independent of mouse movement.
- Rule: never use a global mouseMoved monitor for a background feature. Sample the pointer at the lowest rate the feature allows, and measure CPU with the mouse moving.

## 2026-11-28 Accessibility looked on but Cubby still asked for it
- Symptom: after switching build.sh to Developer ID signing, System Settings showed Cubby's Accessibility switch on, yet Cubby asked for Accessibility again.
- Cause: macOS ties the Accessibility grant to the app's code signature. The entry shown belonged to the old Apple Development signature.
- Fix: remove Cubby with − in Privacy & Security › Accessibility, reopen Cubby, and turn the new entry on.
- Rule: whenever the signing identity changes, tell the user to remove and re-add Cubby in Accessibility; turning the old switch off and on isn't always enough.

## 2026-11-28 Cubby bar self-test checks failed at random
- Symptom: S-018 (Escape closes the bar), S-022 (arrow keys, Return), and S-030 (search) failed in about two of three runs, before and after unrelated refactors, and passed six times in a row when nobody touched the Mac.
- Cause: in the self-test, `CubbyBar.show()` made the panel key and installed global click and key watchers, like the real bar. Typing during a run went into the test's search field, so Escape cleared text instead of closing and Return found nothing. A click anywhere fired "click outside closes the bar". The tests also slept past the bar's background refresh instead of waiting for it.
- Fix: `CubbyBar.takesFocus` is off in test runs (no key focus, no global watchers; the self-test sends keys to the panel directly). `show()` returns its refresh task, which the self-test awaits. Ten runs in a row passed at 103/103 while the user typed and clicked.
- Rule: a self-test must never take keyboard focus or watch global input. Drive test UI directly, and wait for background work instead of sleeping past it.
