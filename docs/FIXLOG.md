# Fix log

## 2026-11-28 Hover-shown apps never hid, and hover cost 3–4% CPU
- Symptom: with Show when hovering on, apps came back but stayed after the pointer left. In a later measurement, Cubby used 3.3 to 4.3% CPU while the mouse moved.
- Cause: Cubby watched the pointer with global and local mouseMoved monitors. While Cubby is the front app (Settings open), macOS sends it no moves over other apps' windows, so the pointer leaving went unseen. The monitors also woke Cubby on every pointer move anywhere on screen.
- Fix: sample `NSEvent.mouseLocation` 5 times a second (0.05 s slack) only while the option is on, and report only zone changes. 0.1% CPU, independent of mouse movement.
- Rule: never use a global mouseMoved monitor for a background feature. Sample the pointer at the lowest rate the feature allows, and measure CPU with the mouse moving.
