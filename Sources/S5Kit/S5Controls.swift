/// What each S5 control does, for the mapping editor: the Djay slot the
/// bridge sends it to, or the bridge's own function. It mirrors `Bridge`;
/// a test presses every control on both and compares.
public enum ControlBinding: Equatable, Sendable {
    /// Rebindable. `step` marks a button that turns a rotary action (−1 or +1).
    case slot(Slot, step: Int = 0)
    /// Built into the bridge.
    case fixed(String)
    /// Analog on the S5 itself; the bridge never sees it.
    case hardware(String)
}

public enum S5Controls {
    public static func binding(_ name: String, shift: Bool, padMode: PadMode = .hotcue) -> ControlBinding? {
        if let (side, control) = Bridge.split(name) { return deck(side, control, shift, padMode) }
        return mixer(name, shift)
    }

    public static func padNote(_ mode: PadMode, _ index: Int) -> UInt8 {
        let n = UInt8(index)
        return switch mode {
        case .hotcue: Catalog.Note.hotcue + n
        case .sections: Catalog.Note.section + n
        case .loop: Catalog.Note.autoLoop + n
        case .stems: Catalog.Note.stems + n
        case .sampler: Catalog.Note.sampler + n
        }
    }

    public static func modeName(_ mode: PadMode) -> String {
        switch mode {
        case .hotcue: "Hot Cue pads"
        case .sections: "Phrase pads"
        case .loop: "Loop pads"
        case .stems: "Stem pads"
        case .sampler: "Sampler pads"
        }
    }

    private static func deck(_ side: Side, _ control: String, _ shift: Bool, _ mode: PadMode) -> ControlBinding? {
        let role: Slot.Role = shift ? .shift : .deck
        func note(_ n: UInt8) -> ControlBinding { .slot(Slot(role, .note, n)) }
        switch control {
        case "shift": return .fixed("Shift")
        case "deck": return .fixed(side == .left ? "Deck A ⇄ C" : "Deck B ⇄ D")
        case "hotcue": return .fixed(modeName(.hotcue))
        case "perf_mode_1": return .fixed(modeName(.sections))
        case "perf_mode_2": return .fixed(modeName(.loop))
        case "freeze": return .fixed(modeName(.stems))
        case "remix": return .fixed(modeName(.sampler))
        case "settings":
            return .fixed(side == .left ? (shift ? "Previous Theme" : "Next Theme") : (shift ? "Brighter" : "Dimmer"))
        case "display_3", "display_4":
            return .slot(Slot(.deck, .cc, shift ? Catalog.CC.jumpSize : Catalog.CC.beatJump),
                         step: control == "display_3" ? -1 : 1)
        case "play": return note(Catalog.Note.play)
        case "cue": return note(Catalog.Note.cue)
        case "sync": return note(Catalog.Note.sync)
        case "flux": return note(Catalog.Note.flux)
        case "loop_push": return note(Catalog.Note.loopPush)
        case "browse_push": return note(Catalog.Note.browsePush)
        case "back": return note(Catalog.Note.back)
        case "view": return note(Catalog.Note.view)
        case "display_1": return note(Catalog.Note.previousSection)
        case "display_2": return note(Catalog.Note.nextSection)
        case "fx_1": return note(Catalog.Note.fxActive)
        case "fx_2", "fx_3", "fx_4": return note(Catalog.Note.fxEnable + UInt8(control.last!.wholeNumberValue! - 2))
        case "browse": return .slot(Slot(role, .cc, Catalog.CC.browse))
        case "loop_encoder": return .slot(Slot(role, .cc, Catalog.CC.loopSize))
        case "touchstrip": return .slot(Slot(.deck, .cc, shift ? Catalog.CC.seek : Catalog.CC.pitchBend))
        case "fx_dial_1": return .slot(Slot(.deck, .cc, Catalog.CC.fxWetDry))
        case "fx_dial_2", "fx_dial_3", "fx_dial_4":
            return .slot(Slot(.deck, .cc, Catalog.CC.fxParameter + UInt8(control.last!.wholeNumberValue! - 2)))
        default:
            guard control.hasPrefix("pad_"), let p = Int(control.dropFirst(4)), (1...8).contains(p) else { return nil }
            return note(padNote(mode, p - 1))
        }
    }

    private static func mixer(_ name: String, _ shift: Bool) -> ControlBinding? {
        let m = Catalog.Mixer.self
        func column(_ prefix: String, _ suffix: String = "") -> UInt8? {
            guard name.hasPrefix(prefix), name.hasSuffix(suffix),
                  let d = Bridge.deckNumber(name.dropFirst(prefix.count).dropLast(suffix.count)) else { return nil }
            return UInt8(d - 1)
        }
        if let i = column("mixer_fader_") { return .slot(Slot(.mixer, .cc, m.volume + i)) }
        if let i = column("mixer_gain_") { return .slot(Slot(.mixer, .cc, m.gain + i)) }
        if let i = column("mixer_eq_hi_") { return .slot(Slot(.mixer, .cc, m.eq + i * 3)) }
        if let i = column("mixer_eq_mid_") { return .slot(Slot(.mixer, .cc, m.eq + i * 3 + 1)) }
        if let i = column("mixer_eq_low_") { return .slot(Slot(.mixer, .cc, m.eq + i * 3 + 2)) }
        if column("mixer_filter_on_") != nil { return .fixed("Filter On") }
        if let i = column("mixer_filter_") { return .slot(Slot(.mixer, .cc, m.filter + i)) }
        if let i = column("mixer_cue_") { return .slot(Slot(.mixer, .note, m.cue + i)) }
        // ◀ / ▶ under the gain work on the column's deck.
        if column("mixer_fx_", "_left") != nil { return .slot(Slot(.deck, .note, Catalog.Note.fxActive)) }
        if column("mixer_fx_", "_right") != nil { return .slot(Slot(.deck, .note, Catalog.Note.stemEQ)) }
        switch name {
        case "crossfader": return .slot(Slot(.mixer, .cc, m.crossfader))
        case "mixer_quantize": return .slot(Slot(.mixer, .note, m.quantize))
        case "mixer_snap": return .fixed("Slip both decks")
        case "mixer_aux_toggle": return .fixed(shift ? "Next Visual" : "Visualizer")
        case "tempo_encoder": return .fixed("Tempo")
        case "tempo_push": return .slot(Slot(.shift, .note, Catalog.Note.resetSpeed))
        case "master_volume": return .hardware("Main")
        case "booth_volume": return .hardware("Booth")
        case "phones_mix": return .hardware("Cue Mix")
        case "phones_volume": return .hardware("Cue Vol")
        default: return nil
        }
    }
}
