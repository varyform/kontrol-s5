# Changelog

## Unreleased

- The screens work without NI's hardware service: when NIHardwareAgent isn't
  running, the bridge drives them directly over USB.

## 0.2.0 — 2026-12-07

- Kontrol S5 Bridge is now a Mac menu bar app instead of a terminal program.
  Its menu shows whether the S5, its screens and the MIDI port are working,
  installs the Djay mapping and can open the bridge at login.
- Both colour screens show the deck: track state, tempo, key, loop and jump
  sizes, level meter and the current pad mode with its eight pads. The right
  screen works too.
- Controls and LEDs follow the full S5 layout: SNAP, QUANTIZE, AUX, the ◀ ▶
  buttons under each gain, all eight screen buttons and FX knob touch.
- New SECTIONS pad mode jumps to Djay 6's named song sections; Shift queues
  the jump for the end of the phrase. Screen buttons step through sections and
  beat-jump.
- ◀ under a gain toggles that deck's FX, ▶ toggles Neural Mix EQ mode.
- Channel level meters light up, and the touchstrip shows track progress.
- Fader and knob positions reach Djay as soon as the S5 connects.
- Quitting darkens the LEDs and blanks the screens.

## 0.1.0

- First bridge: the S5 drives Djay Pro over a virtual MIDI port, with a
  generated Djay mapping and LED feedback.
