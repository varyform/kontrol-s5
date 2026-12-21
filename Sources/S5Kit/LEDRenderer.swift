/// The three LED output reports, without their report ID byte.
public struct LEDFrame: Equatable, Sendable {
    public var decks = [[UInt8]](repeating: [UInt8](repeating: 0, count: S5Layout.deckLEDLength), count: 2)
    public var mixer = [UInt8](repeating: 0, count: S5Layout.mixerLEDLength)

    public init() {}

    /// Every LED at `factor` of its brightness (0...1).
    public func scaled(by factor: Double) -> LEDFrame {
        guard factor < 1 else { return self }
        func scale(_ b: [UInt8]) -> [UInt8] { b.map { UInt8((Double($0) * factor).rounded()) } }
        var f = self
        f.decks = decks.map(scale)
        f.mixer = scale(mixer)
        return f
    }

    /// (report ID, bytes) for each report.
    public var reports: [(UInt8, [UInt8])] {
        [(S5Layout.leftDeckReportID, decks[0]), (S5Layout.rightDeckReportID, decks[1]), (S5Layout.mixerReportID, mixer)]
    }
}

/// Renders bridge state and Djay's feedback onto the LEDs. Djay state nobody
/// reported yet stays dark; nothing is guessed from presses.
public enum LEDRenderer {
    static let on: UInt8 = 127
    static let dim: UInt8 = 24

    static func lit(_ on: Bool) -> UInt8 { on ? Self.on : dim }

    /// Djay colour tokens: 1 red, 2 orange, 3 blue, 4 yellow, 5 green,
    /// 6 azalea, 7 cyan, 8 purple, 9 white.
    static func tokenColor(_ t: UInt8) -> (UInt8, UInt8, UInt8) {
        switch t {
        case 1: (127, 0, 0)
        case 2: (127, 40, 0)
        case 3: (0, 20, 127)
        case 4: (127, 100, 0)
        case 5: (0, 127, 0)
        case 6: (127, 0, 60)
        case 7: (0, 110, 127)
        case 8: (70, 0, 127)
        case 9: (127, 127, 127)
        default: (0, 0, 0)
        }
    }

    public static func render(_ st: BridgeState) -> LEDFrame {
        var f = LEDFrame()
        for side in Side.allCases {
            renderDeck(st, side, &f.decks[side.rawValue])
        }
        renderMixer(st, &f.mixer)
        return f
    }

    private static func renderDeck(_ st: BridgeState, _ side: Side, _ b: inout [UInt8]) {
        func set(_ name: String, _ v: UInt8) { b[S5Layout.deckLEDs[name]!] = v }
        let i = side.rawValue
        let deck = st.deck(side)
        let ch = Catalog.deckChannel(deck)
        let note = { (n: UInt8) in st.isOn(Address(ch, .note, n)) }

        set("play", lit(note(Catalog.Note.play)))
        set("cue", lit(note(Catalog.Note.cue)))
        set("sync_a", lit(note(Catalog.Note.sync)))
        set("sync_b", st.isOn(Address(Catalog.shiftChannel(deck), .note, Catalog.Note.sync)) ? on : 0)
        set("flux", lit(note(Catalog.Note.flux)))
        set("shift", lit(st.shift[i]))
        for n in ["back", "view", "settings", "display_1", "display_2", "display_3", "display_4"] { set(n, dim) }
        if side == .left, st.themeHeld { set("settings", on) }

        // DECK: main colour for A/B, second for C/D.
        let alternate = deck == side.decks.1
        set("deck_a", alternate ? 0 : on)
        set("deck_b", alternate ? on : 0)

        let looping = (0..<Catalog.loopIntervals.count).contains { st.isOn(Address(ch, .cc, Catalog.Info.loop + UInt8($0))) }
        set("loop_a", lit(looping))

        let mode = st.padMode[i]
        for (name, m) in [("hotcue_a", PadMode.hotcue), ("freeze_a", .stems), ("remix_a", .sampler),
                          ("perf_mode_1", .sections), ("perf_mode_2", .loop)] {
            set(name, mode == m ? on : dim)
        }

        for p in 0..<8 {
            let n = UInt8(p)
            let rgb: (UInt8, UInt8, UInt8) = switch mode {
            case .hotcue: tokenColor(st.value(Address(ch, .note, Catalog.Note.hotcue + n)) ?? 0)
            case .sections: tokenColor(st.value(Address(ch, .note, Catalog.Note.section + n)) ?? 0)
            case .loop: note(Catalog.Note.autoLoop + n) ? (0, 127, 0) : (0, 12, 0)
            case .stems:
                p < 4 ? (note(Catalog.Note.stems + n) ? (127, 30, 0) : (12, 3, 0))
                    : (note(Catalog.Note.stems + n) ? (0, 60, 127) : (0, 6, 12))
            case .sampler where st.shift[i]:
                // Instant FX: djay echoes on/off.
                st.isOn(Address(Catalog.shiftChannel(deck), .note, Catalog.Note.sampler + n)) ? (127, 127, 127) : (10, 10, 10)
            case .sampler: note(Catalog.Note.sampler + n) ? (80, 0, 127) : (8, 0, 12)
            }
            let o = S5Layout.padLED(p)
            (b[o], b[o + 1], b[o + 2]) = rgb
        }

        set("fx_1", lit(note(Catalog.Note.fxActive)))
        for k in 0..<3 { set("fx_\(k + 2)", lit(note(Catalog.Note.fxEnable + UInt8(k)))) }

        // Touchstrip: the finger while touched, otherwise how far the track has played.
        let strip = S5Layout.touchstripBlueLED
        if let pos = st.stripPosition[i] {
            b[strip + min(24, Int((pos * 24).rounded()))] = on
        } else {
            let progress = Int(st.value(Address(ch, .cc, Catalog.Info.progress)) ?? 0)
            for k in 0..<min(25, (progress * 25 + 63) / 127) { b[strip + k] = 40 }
        }
    }

    private static func renderMixer(_ st: BridgeState, _ b: inout [UInt8]) {
        func set(_ name: String, _ v: UInt8) { b[S5Layout.mixerLEDs[name]!] = v }
        for (x, letter) in ["a", "b", "c", "d"].enumerated() {
            let ch = Catalog.deckChannel(x + 1)
            set("cue_\(letter)", lit(st.isOn(Address(Catalog.mixerChannel, .note, Catalog.Mixer.cue + UInt8(x)))))
            set("filter_on_\(letter)", lit(st.filterOn[x]))
            set("fx_\(letter)_left", lit(st.isOn(Address(ch, .note, Catalog.Note.fxActive))))
            set("fx_\(letter)_right", lit(st.isOn(Address(ch, .note, Catalog.Note.stemEQ))))

            let level = Int(st.value(Address(Catalog.infoChannel, .cc, Catalog.Info.meter + UInt8(x))) ?? 0)
            let base = S5Layout.meterLEDs[letter]!
            for k in 0..<(level * 11 + 63) / 127 { b[base + k] = k >= 9 ? on : 60 }
        }
        set("quantize", lit(st.isOn(Address(Catalog.mixerChannel, .note, Catalog.Mixer.quantize))))
        // SNAP is slip (FLUX) mode: lit while both decks the S5 is on have it.
        set("snap", lit(Side.allCases.allSatisfy { st.isOn(Bridge.slipAddress(st.deck($0))) }))
        set("aux", lit(st.visualizer))
    }
}
