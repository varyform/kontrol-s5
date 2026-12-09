extension Bridge {
    static func split(_ name: String) -> (Side, String)? {
        if name.hasPrefix("left_") { return (.left, String(name.dropFirst(5))) }
        if name.hasPrefix("right_") { return (.right, String(name.dropFirst(6))) }
        return nil
    }

    static func deckNumber(_ letter: Substring) -> Int? {
        ["a": 1, "b": 2, "c": 3, "d": 4][String(letter)]
    }

    func onButton(_ name: String, _ pressed: Bool) {
        if let (side, control) = Self.split(name) {
            state.focus = side
            deckButton(name, side, control, pressed)
        } else {
            mixerButton(name, pressed)
        }
    }

    private func deckButton(_ name: String, _ side: Side, _ control: String, _ pressed: Bool) {
        let i = side.rawValue
        let deck = state.deck(side)
        // (note, Shift moves it to the Shift channel)
        let target: (UInt8, Bool)?
        switch control {
        case "shift":
            state.shift[i] = pressed
            return
        case "deck":
            if pressed {
                let (a, b) = side.decks
                state.layer[i] = state.layer[i] == a ? b : a
            }
            return
        case "hotcue", "perf_mode_1", "perf_mode_2", "freeze", "remix":
            if pressed {
                state.padMode[i] = switch control {
                case "hotcue": .hotcue
                case "perf_mode_1": .sections
                case "perf_mode_2": .loop
                case "freeze": .stems
                default: .sampler
                }
            }
            return
        case "settings":
            // Left deck: screen theme; right deck: brightness.
            if pressed {
                let step = state.shift[i] ? -1 : 1
                if side == .left { state.themeSteps += step } else { state.brightnessSteps += step }
            }
            return
        case "display_3", "display_4":
            // Beat jump by Djay's jump size; with Shift, change the size.
            if pressed {
                sendRelative(Catalog.deckChannel(deck), state.shift[i] ? Catalog.CC.jumpSize : Catalog.CC.beatJump,
                             control == "display_3" ? -1 : 1)
            }
            return
        case "play": target = (Catalog.Note.play, true)
        case "cue": target = (Catalog.Note.cue, true)
        case "sync": target = (Catalog.Note.sync, true)
        case "flux": target = (Catalog.Note.flux, true)
        case "loop_push": target = (Catalog.Note.loopPush, true)
        case "browse_push": target = (Catalog.Note.browsePush, true)
        case "back": target = (Catalog.Note.back, false)
        case "view": target = (Catalog.Note.view, false)
        case "display_1": target = (Catalog.Note.previousSection, true)
        case "display_2": target = (Catalog.Note.nextSection, true)
        case "fx_1": target = (Catalog.Note.fxActive, false)
        case "fx_2", "fx_3", "fx_4":
            target = (Catalog.Note.fxEnable + UInt8(control.last!.wholeNumberValue! - 2), true)
        default:
            if control.hasPrefix("pad_"), let p = Int(control.dropFirst(4)), (1...8).contains(p) {
                target = (padNote(side, p - 1), false)
            } else {
                target = nil
            }
        }
        guard let (note, shiftable) = target else {
            press(name, pressed, Address(Catalog.genericChannel, .note, genericIndex(name)))
            return
        }
        // Shift+hotcue pad deletes the cue, Shift+section pad queues the jump
        // for the end of the phrase; other pad modes ignore Shift.
        let padShift = control.hasPrefix("pad_") && [.hotcue, .sections].contains(state.padMode[i])
        let shifted = (shiftable || padShift) && state.shift[i]
        let channel = shifted ? Catalog.shiftChannel(deck) : Catalog.deckChannel(deck)
        press(name, pressed, Address(channel, .note, note))
    }

    private func padNote(_ side: Side, _ index: Int) -> UInt8 {
        let n = UInt8(index)
        return switch state.padMode[side.rawValue] {
        case .hotcue: Catalog.Note.hotcue + n
        case .sections: Catalog.Note.section + n
        case .loop: Catalog.Note.autoLoop + n
        case .stems: Catalog.Note.stems + n
        case .sampler: Catalog.Note.sampler + n
        }
    }

    private func mixerButton(_ name: String, _ pressed: Bool) {
        if name == "mixer_aux_toggle" {
            // The AUX button itself. (`mixer_aux` is an on/off state the S5
            // keeps and flips on release; it's ignored.)
            if pressed {
                if state.shift.contains(true) {
                    if state.visualizer { state.visualizerSkips += 1 } else { state.visualizer = true }
                } else {
                    state.visualizer.toggle()
                }
            }
        } else if name == "mixer_aux" {
            // AUX's latched state; see above.
        } else if name.hasPrefix("mixer_cue_"), let d = Self.deckNumber(name.dropFirst(10)) {
            press(name, pressed, Address(Catalog.mixerChannel, .note, Catalog.Mixer.cue + UInt8(d - 1)))
        } else if name.hasPrefix("mixer_filter_on_"), let d = Self.deckNumber(name.dropFirst(16)) {
            if pressed {
                state.filterOn[d - 1].toggle()
                sendFilter(d)
            }
        } else if name.hasPrefix("mixer_fx_"), name.hasSuffix("_left"),
                  let d = Self.deckNumber(name.dropFirst(9).dropLast(5)) {
            // ◀ under the gain: that deck's FX on/off.
            press(name, pressed, Address(Catalog.deckChannel(d), .note, Catalog.Note.fxActive))
        } else if name.hasPrefix("mixer_fx_"), name.hasSuffix("_right"),
                  let d = Self.deckNumber(name.dropFirst(9).dropLast(6)) {
            // ▶ under the gain: Neural Mix EQ mode (the EQs control stems).
            press(name, pressed, Address(Catalog.deckChannel(d), .note, Catalog.Note.stemEQ))
        } else if name == "tempo_push" {
            press(name, pressed, Address(Catalog.shiftChannel(state.deck(state.focus)), .note, Catalog.Note.resetSpeed))
        } else if name == "mixer_snap" {
            if pressed { toggleSlip() }
        } else if name == "mixer_quantize" {
            press(name, pressed, Address(Catalog.mixerChannel, .note, Catalog.Mixer.quantize))
        } else {
            press(name, pressed, Address(Catalog.genericChannel, .note, genericIndex(name)))
        }
    }

    /// Djay's filter is always live (centre is off), so FILTER ON sends the
    /// centre when off and the knob when on.
    /// SNAP switches djay's slip (FLUX) mode for the two decks the S5 is on:
    /// on for both unless both already have it, then off for both. It
    /// presses their FLUX buttons' addresses, so it needs no mapping of its own.
    func toggleSlip() {
        let decks = Side.allCases.map { state.deck($0) }
        let on = !decks.allSatisfy { state.isOn(Self.slipAddress($0)) }
        for d in decks where state.isOn(Self.slipAddress(d)) != on {
            send(Self.slipAddress(d), 127)
            send(Self.slipAddress(d), 0)
        }
    }

    static func slipAddress(_ deck: Int) -> Address { Address(Catalog.deckChannel(deck), .note, Catalog.Note.flux) }

    func sendFilter(_ deck: Int) {
        let i = deck - 1
        let v = state.filterOn[i] ? state.filterKnob[i] : 0.5
        sendAbsolute(Address(Catalog.mixerChannel, .cc, Catalog.Mixer.filter + UInt8(i)), to7(v))
    }
}
