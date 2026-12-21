# Changelog

## 1.2.0 — 2026-12-21

- Shift+FREEZE pads pre-trigger the stems: the mute (top row) or solo
  (bottom row) comes in at the next phrase, and pressing the pad again calls
  it off. To get it, choose **Install Mapping in djay…** again, then select
  the new mapping in djay's MIDI settings: djay 6.0.3 imports it without
  switching to it.
- Hold the left deck's top-left screen button to pick a theme: the left
  screen shows them all, BROWSE goes through them, and the right screen shows
  its deck in the one picked. Let go to keep it. A tap still goes to the next
  theme, now as the button comes up.
- **Install Mapping in djay…** says what to do in djay first, and the window
  says the mapping was sent to djay, not that djay uses it: the bridge can't
  see which one djay has selected.

## 1.1.0 — 2026-12-16

- A new theme, **Bulldozer**, looks like the S5's screen in Traktor: djay's
  waveform in Traktor's blue, white and red over the beat grid with numbered
  cue flags, the beat in the bar, the time left to the millisecond, tempo and
  BPM to two decimals with key lock, quantize, sync and master, the overview
  and the FX knobs. Like Traktor's screen, it has no pads.
- A sixth visualizer, **Aurora**: northern lights over both screens, three
  curtains swaying under the stars, lit by the bass, mids and treble (or each
  screen's deck level) and flaring on kicks. It joins the rotation even if
  you've picked effects before.

## 1.0.0 — 2026-12-16

- djay's track shows in every theme, not only the tiles ones, each in its
  own way: the title, artist and time left, and the cover where there's room
  for one (Orbit's platter, Drummer's panel). Commander types the title on
  its command line, Receipt prints it as the shop's name, Departures flips
  it onto the board, and Transit's stops are the track's cues.

## 0.9.0 — 2026-12-15

- The screens show what djay knows of each track, from the feed djay sends
  Rane's SYSTEM ONE mixer: the bridge opens a second MIDI port named like
  that mixer's (**Rane SYSTEM ONE Port 2**). Nothing changes in djay; **Track
  Info from djay** in the menu turns it off.
  - The tiles themes show the track: cover, title, artist, key and the time
    left, amber in the last 30 seconds and red in the last 15. Play and
    pause are an icon, so pre-trigger's blink no longer shifts the tags.
  - The HOTCUE pads are named after djay's sections (Intro, Drop…), and the
    screen shows the section playing with a countdown to the next.
  - djay's overview waveform, coloured by section, with the playhead and the
    cues, takes the level meter's place.
  - A new **Waveform** theme scrolls djay's detailed waveform past the
    playhead, with beat lines and the cues.
  - Touching or turning BROWSE shows djay's library on that side's screen,
    with covers, keys, BPM and lengths. The track on the other deck is
    marked, and the keys that mix with it sit in a pill.
- The window's bar says "djay sending track info" while the feed is on, and
  the window's theme previews show sample tracks.

## 0.8.0 — 2026-12-11

- The app updates itself from the GitHub releases (Sparkle): it checks once
  a day and offers new versions; **Check for Updates…** in the menu checks
  now. This version has to be installed by hand; later ones arrive by
  themselves.
- The mapping editor's **Learn** button: touch a control on the S5 to open
  its editor, like MIDI learn.
- Each theme in the window shows both screens, the S5's two decks live for
  the one in use.
- The menu bar menu is grouped: status, the window and mapping, the screens,
  then the app itself, each with an icon. **Install Djay Mapping…** is now
  **Install Mapping in djay…**.
- The brightness button in the Themes toolbar has a sun next to its level.
- Cassette: the opening along the bottom narrows towards the edge as on a
  real tape (it was drawn as a lopsided triangle), the tape winds onto the
  left reel to match the reels' clockwise turn, and the brown strip between
  the reels is gone.
- The window's bar says "Screens off" when the screens can't be drawn, with
  the reason in its tooltip.

## 0.7.1 — 2026-12-09

- The window's tabs are macOS's own segmented control, matching the other
  toolbar buttons, with the system's glass lens when you drag between them.
  ⌘1–⌘3 switch tabs from the View menu.

## 0.7.0 — 2026-12-09

- A window (**Open Kontrol S5 Bridge…** in the menu, or open the app again)
  in macOS's glass style, with three tabs in its toolbar and a bar showing
  the S5, its screens, the MIDI port, djay and whether djay has the mapping:
  - Themes: every theme drawn sharp at the Mac's resolution, the one in use
    and the one under the pointer following the S5's deck live; click one
    to use it. Brightness is there too.
  - Visualizer: the visualizer's effects and the screensaver's modes playing
    under the pointer. Choose which take turns, how often the visualizer
    changes effect (or only with Shift+AUX), and when the screensaver
    starts (or never).
  - Mapping: the mapping editor, which was its own window, its buttons in
    the toolbar.
- On macOS 26 and later the app draws in the system's current style (Liquid
  Glass): it's now built as an app for the current macOS, not for macOS 14.
- Shift+REMIX pads play djay's Instant FX pads (Landing, Echo Out, Reverb
  Out, Gate…). While Shift is held in sampler mode, the pads light while
  their effect is on and the screens show them as FX PADS. djay's HOLD
  switch decides whether they latch; the screens add HOLD while it's on,
  also when switched in djay. Reinstall the djay mapping to use them.
- Shift+FX 1–3 buttons switch that slot to its next effect. They were mapped
  to djay's FX Select, which needs the effect's name and did nothing.
  Reinstall the djay mapping to use them. The mapping editor no longer offers
  djay actions like it that need a value set in djay itself.
- The mapping editor lightens the control under the pointer, and the one
  being edited, instead of drawing a ring round it.

## 0.6.0 — 2026-12-09

- Six new themes that each draw the deck as something else:
  - Departures: a split-flap board, the pads as departures (set cues on
    time, empty ones cancelled), the key as the gate.
  - Receipt: a till receipt printing out of a slot, the pads as line items,
    the dry/wet as the total, the track position as a part-inked barcode.
  - Transit: a light metro sign, the track as the line with a "you are
    here" marker, the loop as a circular service, the pads as route bullets.
  - Poster: the whole screen in the key's colour, the key too big to fit.
  - Notebook: ruled paper and ballpoint, the key circled in red pen, the
    pads as wobbly hatched boxes.
  - Cassette: the reels hold what's left of the track and turn while it
    plays; the pads are tape-deck keys.
- A mapping editor (menu: Edit Mapping…) draws the S5 with every control
  labelled by what it does in djay, like macOS's Keyboard Viewer. Hold Shift
  (on the S5 or the Mac's keyboard) or click SHIFT to see the Shift layer,
  click a pad mode or DECK to see those pads and decks. Click a control to
  give it any of djay's actions, or a key path of your own. Controls light
  up as you use them on the S5. Install in djay to use the changes. The
  window resizes, the S5 scaling with it. Changes can be undone and redone
  (⌘Z, ⇧⌘Z or the toolbar), and right-clicking a control resets it to the
  default.
- Mapping presets: keep mappings under names of your own and switch between
  them, with Default (the mapping as it ships) always there. Changes save to
  the preset in use; Reset to Default clears them.
- Shift now works with every deck button and pad: on those that had no Shift
  function (◀ back, the library button, FX on, next section, loop, stem and
  sampler pads), Shift does the same as without it until you give it
  something else. Reinstall the djay mapping to keep them working with Shift.
- Classic runs edge to edge: the tiles and pads fill the screen with only
  hairline seams between them, and empty pads show as blank tiles.

## 0.5.0 — 2026-12-09

- The screens show NM next to SYNC/MASTER while a deck's EQ is in Neural
  Mix mode, whether it was switched on the S5 or in djay. Spec shows it as
  a light after the FX slots.
- Orbit: the loop size and the LOOP and FX labels sit centred in their chips.
- Pad labels sit centred on the pads in the tile themes and Orbit; they were
  a little high, long ones like PHRASE 1 more so.
- SNAP toggles FLUX (djay's slip mode) on the two decks the S5 is on at
  once, and lights while both have it.
- The screens show where the S5's FX knobs put each effect's parameter, as
  a bar under its slot (Spec and Radio: under its light; Commander: a
  Params row), and the dry/wet as a percentage where a theme has room.
  djay doesn't report these itself, so changes made on the computer don't
  show. Commander's Shift row made way for it.
- The drummer theme is now called Drummer. If it was your screen theme, it
  stays selected.
- Releases come as a disk image to drag the app from into Applications,
  instead of a zip.
- The app is published under the MIT licence, and the README says it isn't
  affiliated with Native Instruments or Algoriddim.

## 0.4.0 — 2026-12-08

- The key is shown in djay's colour for it (mint 1, yellow 4, orange 5, red
  6, purple 9, indigo 10, cyan 12…), in every theme that uses colour; Spec,
  Matrix and Radio keep their own one-colour displays.
- A drummer theme: a wood-slat studio wall, an info panel with a red
  progress bar, the pads as drums wrapped in their cue colours, and a tiny
  bearded drummer who plays harder and faster the louder the deck is.
- The screens show whether each deck is playing again: they read djay's
  play/pause echo, as the PLAY buttons do, instead of an output djay only
  sends once at load. The screensaver uses it too. Install the Djay mapping
  again to drop the unused output.
- Commander, a theme after Norton Commander, Volkov Commander and Far
  Manager: a blue text-mode screen with the pad modes as the menu bar, the
  pads listed as files in their cue colours, key, tempo, loop and FX in an
  info column, position and level as shaded bars, and the screen buttons as
  the function-key bar.
- Matrix, a theme of green code falling down a black screen, a row at a time
  with glyphs flickering as in the film, the deck as a terminal readout and
  the pads as glowing slots. It redraws the screens 15 times a second.
- The SECTIONS pad mode is now PHRASES, as djay calls them, and its pads read
  "PHRASE 1" to "PHRASE 8" instead of "§1" to "§8" ("PHR 1" where the full
  name doesn't fit).
- The screensaver waits a minute instead of 10 seconds.
- The screens show each deck's FX: whether its FX section is on and which of
  effect slots 1–3 are enabled, in place of the jump size, which djay never
  reported. djay doesn't send which effect is in a slot, so there are no
  names. Install the Djay mapping again to drop the unused jump outputs.
- Spec, a theme after a black instrument panel: thin monospaced numerals for
  key, tempo and loop, a dot grid for track position and level, and pads as
  off-white keycaps tinted by their cue, with a red ring on engaged ones.

## 0.3.0 — 2026-12-08

- Brightness for the S5's LEDs and screens: the right deck's top-left screen
  button steps it down (100, 60, 30, 10%), Shift steps it up; also in the
  menu, and remembered.
- An app icon: a small S5 with glowing screens, colour pads and two faders,
  made in Icon Composer so it follows the light, dark and clear looks.
- The top-left screen button switches the screen theme (Shift goes back),
  remembered like a pick from the menu.
- A screensaver: once no deck has played and the S5 sat untouched for 10
  seconds, its screens go black with Mystify, lines or Bézier curves bouncing
  across both screens. Playing a deck or touching any control wakes them.
- Radio, a theme styled as an old radio-cassette: a backlit VU meter on the
  deck level, lamps for play, sync, master and shift, amber windows for key
  and loop, the pad mode as a band selector, a tuning dial with tempo and
  track position, and the pads as eight chrome piano keys.
- `bin/ni-agent disable` (or `mise run ni-off`) stops NI's hardware agent and
  keeps it from starting again, so the bridge has the screens to itself;
  `enable` (`mise run ni-on`) brings it back for NI's own software.
- The menu bar icon is a small S5: two screens with pads under them and
  two faders between.
- Shift+PLAY is djay's Pre-Trigger Play/Pause: a playing deck stops at the
  end of its section, a paused one starts on the next section boundary.
  Install the Djay mapping again to get it.
- The screens work without NI's hardware service: when NIHardwareAgent isn't
  running, the bridge drives them directly over USB.
- Screen themes, picked from the menu: Classic, Graphite (the new default),
  Carbon, Midnight, Studio and Arcade. They add gradients, generated textures,
  bevelled or glowing pads and segmented meters, dithered so gradients don't
  band on the S5's 16-bit screens.
- Orbit, a theme with its own layout: the deck as a platter with the track's
  progress round its rim and the level inside it, tempo on a pitch-fader
  scale, loop and jump as chips.
- AUX turns both screens into a visualizer: comets, plasma, waves, a star
  warp and a spectrogram, flowing from one screen to the other. It listens to
  what the Mac plays (macOS 14.2+, after you allow recording system audio):
  levels, spectrum, waveform and kicks. Otherwise it follows djay's deck
  levels. Shift+AUX skips to the next effect. AUX no longer sends MIDI.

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
