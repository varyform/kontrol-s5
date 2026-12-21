<p align="center"><img src="docs/screens/app-icon.png" width="128" alt=""></p>

<h1 align="center">Kontrol S5 Bridge</h1>

A macOS menu bar app that makes the Native Instruments **Traktor Kontrol S5**
a full controller for **djay Pro 6**: every button, knob and fader, the LEDs
and both colour screens.

djay only speaks MIDI and the S5 only speaks HID, so the bridge sits in the
middle. It reads the S5 over HID and sends MIDI to djay on a virtual port
called **Kontrol S5 Bridge**. It lights the LEDs and draws the screens from
what djay sends back.

![Both S5 screens in the Orbit theme, each with its track from djay (cover, title, artist and time left): deck A playing with its hotcues named after the sections, its level pulsing, deck B paused in PHRASES mode](docs/screens/orbit-playing.webp)

## Requirements

- macOS 14 or later.
- djay Pro 6.
- Nothing from Native Instruments. When NI's hardware service
  (NIHardwareAgent, installed with Traktor or Native Access) is running, the
  bridge draws the screens through it, so Traktor and the bridge can share the
  S5. Otherwise it drives the screens directly over USB.

## Install

1. Download the disk image from the latest release, open it and drag
   `Kontrol S5 Bridge.app` to Applications (or build it, see Development).
2. Open it. A sliders icon appears in the menu bar.
3. Choose **Install Mapping in djay…** and say yes when djay asks to import
   it. Then check djay's MIDI settings: the *Kontrol S5 Bridge* device should
   use the new mapping. djay 6.0.3 imports it without switching to it, and
   keeps an earlier one beside it (the new one gets a number, like *Kontrol S5
   Bridge 1*), so select the new one there. The same goes each time you
   install the mapping again, after an update or a change in the editor.
4. Optionally turn on **Open at Login**.

It updates itself: once a day it looks for a newer release on GitHub and
offers to install it (Sparkle, checking each update against the app's own
key). **Check for Updates…** in the menu looks now. Versions before 0.8.0
have to be updated by hand once.

**Open Kontrol S5 Bridge…** in the menu (⌘,), or opening the app again,
opens its window (pictures under [Screens](#screens)). Its toolbar has
three tabs (⌘1–⌘3), and a bar along its foot shows whether the S5, its
screens, the MIDI port and djay are working and whether the mapping has
changed since you last sent it to djay:

- **Themes**: every theme on both screens, drawn sharp at the Mac's
  resolution; click one to use it. The one in use and the one under the
  pointer show the S5's decks live. Also the screens' and LEDs' brightness.
- **Visualizer**: the AUX visualizer's effects and the screensaver's modes,
  playing under the pointer. Untick the ones you don't want, choose how
  often the visualizer changes effect and when the screensaver starts (or
  never).
- **Mapping**: the mapping editor (see [Mapping editor](#mapping-editor)),
  its buttons in the toolbar; **Edit Mapping…** in the menu opens it
  directly.

The menu also shows the connections and picks the screens' theme: Classic,
Graphite, Waveform, Carbon, Midnight, Studio, Arcade, Orbit, Radio, Spec, Commander,
Matrix, Drummer, Bulldozer, Departures, Receipt, Transit, Poster, Notebook or
Cassette. Orbit has its own layout: the deck as a platter with the track's
progress round its rim and the level inside, tempo on a pitch-fader scale.
Radio is an old radio-cassette: a backlit VU meter for the
level, a tuning dial for tempo and track position, lamps for play and sync,
and the pads as a row of chrome piano keys. Spec is a black instrument
panel: thin numerals for key, tempo and loop, a dot grid for position and
level, and off-white keycaps tinted by their cue. Commander is a DOS file
manager in the style of Norton Commander, Volkov Commander and Far Manager:
the pad modes as its menu bar, the pads listed as files, and the S5's screen
buttons as the function-key bar. Matrix is green code falling down a black
screen, with the deck as a terminal readout. Drummer is a drummer's studio:
a wood-slat wall, the pads as drums wrapped in their cue colours, and a tiny
bearded drummer who plays as hard and as fast as the deck is loud. Matrix
and Drummer are animated, so they keep redrawing the screens (15 and 20
times a second), like the visualizer. Bulldozer looks like the S5's screen
in Traktor: the title in blue, a big blue, white and red waveform over the
beat grid with numbered cue flags, the beat in the bar as four boxes, the
time left to the millisecond, tempo and BPM to two decimals, key lock and
quantize, the overview, and the FX knobs as bars. It needs djay's track
info for most of that, and like Traktor's it shows no pads.

Every layout shows the deck's FX: whether its FX section is on and which of
effect slots 1–3 are enabled. Once you turn the S5's FX knobs, it also shows
where they put each slot's parameter (as a bar under the slot) and the
dry/wet. djay doesn't tell controllers which effect is in a slot, the
beat-jump size, or effect settings changed on the computer, so the screens
can't show those; and since the knobs pick up djay's value before taking
over, a knob's position can differ from djay's until it has.

## Track info from djay

![Both S5 screens: deck A in the Waveform theme, its waveform scrolling past the playhead, and deck B browsing djay's library with deck A's track and the keys that mix with it marked](docs/screens/djay-feed.webp)

djay's MIDI mapping only sends numbers. But djay Pro 6 also drives the
screens of Rane's SYSTEM ONE mixer, so the bridge opens a second MIDI port
named like that mixer's, **Rane SYSTEM ONE Port 2**, and djay sends it what
those screens show. Nothing changes in djay: no device to pick, the decks
and audio stay as they are. **Track Info from djay** in the menu turns it
off; the window's bar says "djay sending track info" while it's on.

- **The track** on each deck screen: the cover with the deck letter, title,
  artist, key and the time left (amber in the last 30 seconds, red in the
  last 15). Play and pause are an icon, so pre-trigger's fast blink doesn't
  shift the tags after it.
- **Sections**: the HOTCUE pads are named after djay's sections (Intro,
  Buildup, Drop…) in their colours, and the screen shows the section playing
  and counts down to the next: DROP IN 8 BARS, then beats in the last four.
- **The overview waveform**, coloured by section, with the part played
  dimmed, the playhead and a tick for each cue.
- **The Waveform theme**: djay's detailed waveform scrolling past the
  playhead, about 7½ seconds across, with beat and bar lines and the cues;
  tempo, loop and FX move into the header. It draws 30 times a second while
  the deck plays.
- **The library**: touching or turning BROWSE shows djay's list on that
  side's screen, as long as the knob is touched and a few seconds after;
  pushing it loads the track as before. Each row has its cover, title,
  artist, key, BPM and length; played tracks are ticked. The track on the
  other side's deck is marked with its letter, and keys that mix with its
  key (the same, a step either way on the Camelot wheel, or its relative)
  sit in a pill.

The tiles themes (Classic, Graphite, Waveform, Carbon, Midnight, Studio,
Arcade) show all of it, and Bulldozer all but the section names. The other themes show the track in their own way:
the title, artist and time left, and the cover where there's room (Orbit's
platter, Drummer's panel). Commander types the title on its command line,
Receipt prints it as the shop's name, Departures flips it onto the board,
Radio prints it on the VU meter, and Transit's stops are the track's cues.
The library shows in every theme. It follows djay's single library view; its split view
isn't read yet ([#1](https://github.com/varyform/kontrol-s5/issues/1)).

## Screens

The Themes tab, every theme as the S5 shows it, the one in use following the
S5's deck live:

![The app's Themes tab: a grid of all the themes drawn as deck screens, Graphite selected and marked LIVE](docs/screens/app-themes.webp)

The Visualizer tab: the AUX visualizer's effects across both screens, each
playing under the pointer (the screensaver's modes are further down):

![The app's Visualizer tab: Comets, Plasma, Waves, Warp, Spectrum and Aurora previews, each spanning both screens, with tick boxes](docs/screens/app-visualizer.webp)

The theme picker: hold the left deck's top-left screen button and turn
BROWSE. The left screen shows every theme, the right one its deck in the one
picked; let go to keep it.

![Both S5 screens: the left one a grid of all the themes with one framed, moving through them, the right one deck B drawn in the framed theme](docs/screens/theme-picker.webp)

## Mapping editor

![The Mapping tab: the S5 drawn with each control labelled by its djay action, then its Shift layer](docs/screens/app-mapping.webp)

The editor draws the S5 with every control labelled by what it does, like
macOS's Keyboard Viewer. Hold Shift on the S5 or on the Mac's keyboard, or
click SHIFT (on the drawn S5 or in the toolbar), to see the Shift layer; click HOTCUE, FREEZE, REMIX, the pad
mode screen buttons or DECK to see those pads and decks. Controls light up
as you use them on the S5.

Click a control to pick one of djay's actions for it (the editor reads
djay's own list and names), or type a key path. With **Learn** on in the
toolbar, touching a control on the S5 opens it instead (hold Shift on the
S5 to reach its Shift layer). Actions that start with
`turntable.` follow the deck, so a change to the left PLAY applies to every
deck. Yellow marks changes; grey Shift labels do the same as without Shift;
italic ones are built into the bridge (pad modes, DECK, themes, SNAP, AUX,
FILTER ON, TEMPO) and can't be rebound. Right-click a control to reset it to the
default; ⌘Z and ⇧⌘Z (or the toolbar arrows) undo and redo changes.
Choose **Install in djay** to use the changes, then select the new mapping in
djay's MIDI settings (see [Install](#install)).

The presets menu keeps mappings under names of your own: **Save as
Preset…**, then pick one to switch to it. Changes save to the preset in use
as you make them. **Default** is the mapping as it ships; changes made on it
stay unsaved until you save them as a preset. **Reset to Default…** clears
the changes of the preset in use. The mapping in use is kept in
`~/Library/Application Support/Kontrol S5 Bridge/mapping.json`, the presets
in `presets.json` beside it.

## Controls

The left side plays decks A/C and the right side B/D; **DECK** switches
between them. **Shift** gives the second function listed below; where
there's none, Shift does the same as without it. The mapping editor changes
any of these.

| Control | Does | With Shift |
|---|---|---|
| PLAY | play/pause | pre-trigger: stop at the end of the section, or start on the next section boundary |
| CUE | cue | go to start |
| SYNC | sync | make sync master |
| FLUX | slip on/off | slip while held |
| BROWSE turn / push | scroll library / load to deck (the screen shows the library while BROWSE is in use) | sources / preview |
| ◀ (back) | library back | (same) |
| LOOP turn / push | loop size / loop on/off | move loop / reloop |
| Touchstrip | pitch bend (LEDs show track progress) | seek |
| HOTCUE pads | hotcues 1–8 in their colours | delete hotcue |
| FREEZE pads | stem mute (top row) / solo (bottom row) | pre-trigger: the mute or solo at the next phrase |
| REMIX pads | sampler 1–8 | djay's Instant FX pads 1–8 (Landing, Echo Out…), lit while on; djay's HOLD decides if they latch; the screens show them as FX PADS, with HOLD when it's on |
| FX buttons | FX on, effects 1–3 on | next effect in slots 1–3 |
| FX knobs | wet/dry, effect parameters 1–3 | |

Screen buttons:

| | Left column | Right column |
|---|---|---|
| 1 | left deck: next screen theme (Shift: previous), or hold it and turn BROWSE to pick one from previews; right deck: brightness | show/hide library |
| 2 | previous section (Shift: first) | beat jump back |
| 3 | next section | beat jump forward (Shift: jump size) |
| 4 | PHRASES pad mode | LOOP pad mode |

- **Brightness** (right deck, top-left screen button) dims every LED and both
  screens a step per press: 100, 60, 30, 10% and round to full; Shift goes a
  step brighter. It's also in the menu, and remembered. With NI's hardware
  agent running, the left deck's button dims too: that's the agent's own
  brightness control (`mise run ni-off` stops it).
- **PHRASES** pads jump to djay 6's named phrases (Intro, Drop…) in
  their colours. Shift+pad queues the jump for the end of the phrase.
- **LOOP** pads set loops of ¼ to 32 beats.

Mixer:

- **Faders, gain, EQ, crossfader** control djay's mixer.
- **FILTER knob and FILTER ON** control djay's filter. djay's filter has no
  off switch, so FILTER ON is emulated by centring it.
- **CUE** buttons control headphone cue.
- **◀ / ▶ under each gain**: that deck's FX on/off / Neural Mix EQ mode
  (the screens show NM while it's on, also when switched in djay).
- **QUANTIZE** toggles djay's quantize.
- **SNAP** toggles FLUX (djay's slip mode) on the two decks the S5 is on at
  once, lit while both have it: scratches, loops and cues play over the
  track, which carries on underneath and picks up where it would have been.
- **AUX** turns both screens into a visualizer: comets, plasma, waves, a star
  warp, a spectrogram and an aurora that flow from one screen to the other. It listens
  to what the Mac plays (macOS 14.2+; it asks once for permission to record
  system audio) and follows the levels, the spectrum, the waveform and the
  kicks; without that it follows djay's deck levels. It changes effect every
  20 seconds (set in the window); **Shift+AUX** skips to the next one. Press AUX again for the
  decks.
- **TEMPO** turns the tempo of the deck last touched; pushing it resets the
  tempo.
- **Level meters** show the channel levels.
- **Screensaver**: when no deck has played and the S5 sat untouched for a
  minute (or as long as set in the window), the screens go black with Mystify (bouncing lines or Bézier
  curves trailing echoes, across both screens). Play a deck or touch any
  control to wake them; that control still does its job.

Unassigned controls send on MIDI channel 16, so they can be MIDI-learned in
djay.

## Development

```sh
mise run app       # build and (re)launch the app
mise run test      # S5Kit tests
mise run build     # dist/Kontrol S5 Bridge.app, Developer ID signed
mise run release   # notarized and stapled, plus a disk image
mise run publish   # the GitHub release, with Sparkle's appcast (tag pushed first)
mise run ni-off    # stop NI's hardware agent and keep it from starting
mise run ni-on     # let it run again (Traktor and Native Access need it)
```

- `Sources/S5Kit`: everything testable without hardware.
  - The S5's HID layout, the input decoder, the bridge logic.
  - The djay catalog, the mapping generator and the user's changes to it.
  - What each S5 control does, for the mapping editor (checked against the
    bridge by a test), and djay's action list, read from the installed app.
  - LED and screen rendering.
  - djay's SYSTEM ONE feed: its messages (`SystemOne`, the schema read from
    djay's binary), the decks and library as it describes them.
  - The S5 screen frame format and NI's service messages.
- `Sources/KontrolS5`: the app.
  - IOKit HID and CoreMIDI.
  - The screens, through NI's service (Mach message ports) or directly over
    USB (IOUSBHost).
  - The menu, the window (`Window/`), and the mapping editor (`Editor/`)
    with its presets.
- `App/AppIcon.icon`: the app icon, an Icon Composer document; open it in
  Icon Composer to change it. `bin/build-app` compiles it with `actool`.

To see the raw controls, quit the app and run
`"dist/Kontrol S5 Bridge.app/Contents/MacOS/KontrolS5" monitor`.
`KontrolS5 mapping <file>` writes the djay mapping to a file.
`mise run feed-log` relaunches the app logging djay's SYSTEM ONE feed to
`~/Library/Logs/Kontrol S5 Bridge`, with covers and waveforms saved beside it
(`-systemOneLog YES`). `bin/make-readme-animation` renders the README's
animated screens.
`bin/make-window-pictures` takes the README's screenshots of the window
(`docs/screens/app-*.webp`) from the built app, putting its settings back
afterwards.
`S5_THEME_PREVIEW=<dir> swift test --filter writesPreviews` renders every
theme to PNGs as the S5 shows them (16-bit, dithered);
`S5_VIS_PREVIEW=<dir> swift test -c release --filter writesVisualizerPreviews`
writes PNG frames of each visualizer effect, and
`S5_VIS_PREVIEW=<dir> swift test --filter ScreensaverTests` of the
screensaver.

## Credits

- The S5's HID layout follows Serveny's notes in
  [mixxx-traktor-s5-mapping](https://github.com/Serveny/mixxx-traktor-s5-mapping),
  checked on a real unit.
- NI's hardware service protocol and the colour screen format were worked out
  by [Encdr](https://github.com/RufusIbiza/Encdr). This app reimplements them;
  it uses no Encdr code.
- [S4MK3-HID-MIDI-BRIDGE](https://github.com/jtoronto/S4MK3-HID-MIDI-BRIDGE)
  showed the approach and the djay outputs for the S4 MK3.
- Talking to djay as a SYSTEM ONE: Kyle Awayan's
  [djay-pro-bridge](https://github.com/kyleawayan/djay-pro-bridge) showed
  the handshake and framing, and David Lane's
  [s8-djay-bridge](https://github.com/DavidMrLane/s8-djay-bridge) showed it
  could drive a Traktor's screens, waveforms and library. This app uses
  neither's code.

## License

MIT, see [LICENSE](LICENSE).

Kontrol S5 Bridge is an independent project, not affiliated with, endorsed
by or supported by Native Instruments or Algoriddim. Traktor and Kontrol are
trademarks of Native Instruments; djay is a trademark of Algoriddim. The
names are used only to say what the app works with.
