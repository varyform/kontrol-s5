/// Everything one deck screen shows; a screen is redrawn only when its page changes.
public struct Page: Equatable, Sendable {
    public struct Pad: Equatable, Sendable {
        public var label: String
        public var color: RGB
        public var on: Bool
        /// Shown instead of `label` where that won't fit at full size.
        public var short: String? = nil
    }

    public var deck: Int
    public var loaded: Bool?
    public var playing: Bool
    public var key: String?
    /// djay's colour for `key`.
    public var keyColor: RGB? { key.flatMap(Catalog.keyColor) }
    /// (percent, ±range)
    public var tempo: Tempo?
    public var loopSize: String?
    public var looping: Bool
    /// The deck's FX section, and which of its three effect slots are on.
    /// djay reports only on/off, not which effect sits in a slot.
    public var fx: Bool
    public var fxSlots: [Bool]
    /// Where the S5's FX knobs last put each slot's parameter and the
    /// dry/wet, 0...1; nil until turned on this deck. djay doesn't report
    /// them, and with pickup it follows a knob only once it passes djay's
    /// own value, so these can differ from djay until then.
    public var fxParameters: [Double?]
    public var fxWetDry: Double?
    /// `fxWetDry` as a percentage, for display.
    public var wetDry: String? { fxWetDry.map { "\(Int(($0 * 100).rounded()))%" } }
    public var meter: UInt8
    /// How far the track has played, 0...1.
    public var progress: Double?
    public var synced: Bool
    public var master: Bool
    /// djay's Neural Mix EQ (the ▶ under the gain), not the plain EQ.
    public var neuralMix: Bool
    public var shift: Bool
    public var mode: PadMode
    /// Shift held in sampler mode: the pads are djay's Instant FX.
    public var instantFX: Bool
    /// djay's Instant FX HOLD switch: the FX pads play only while held.
    public var fxHold: Bool
    /// Pads lit in djay's colours (cues, phrases) rather than on while active.
    public var colourPads: Bool { mode == .hotcue || mode == .sections }
    public var pads: [Pad]
    /// The track from djay's SYSTEM ONE feed, when it's on.
    public var track: Track?
    /// djay's library, shown instead of the deck while BROWSE is in use.
    public var browser: Browser?
    /// The theme picker over everything else (left screen only).
    public var themePicker: Bool

    public struct Tempo: Equatable, Sendable {
        public var percent: Double
        public var range: Int
    }

    /// A playing waveform, redrawn every frame like the animated themes.
    public var scrolling: Bool { track?.wave != nil && (track?.motion?.perSecond ?? 0) != 0 }

    /// Sets the track from djay's feed; hotcue pads take their cues' names and colours.
    public mutating func show(_ track: Track?) {
        self.track = track
        guard let track, mode == .hotcue, !instantFX else { return }
        for (k, cue) in track.cues.enumerated() {
            guard let cue else { continue }
            pads[k] = Pad(label: cue.name.isEmpty ? "\(k + 1)" : cue.name.uppercased(), color: cue.color, on: true)
        }
    }

    public init(_ st: BridgeState, _ side: Side) {
        let deck = st.deck(side)
        let i = UInt8(deck - 1)
        let ch = Catalog.deckChannel(deck)
        let info = Catalog.infoChannel
        func note(_ n: UInt8) -> Bool { st.isOn(Address(ch, .note, n)) }
        func flag(_ a: Address) -> Bool? { st.value(a).map { $0 > 0 } }
        /// The one interval Djay reports active, if exactly one is.
        func single(_ base: UInt8, _ intervals: [(String, String)]) -> String? {
            let on = intervals.indices.filter { st.isOn(Address(ch, .cc, base + UInt8($0))) }
            return on.count == 1 ? intervals[on[0]].1 : nil
        }

        self.deck = deck
        mode = st.padMode[side.rawValue]
        let fxPads = mode == .sampler && st.shift[side.rawValue]
        instantFX = fxPads
        fxHold = st.isOn(Address(ch, .note, Catalog.Note.instantFxHold))
        let fxCh = Catalog.shiftChannel(deck)
        pads = (0..<8).map { p in
            let n = UInt8(p)
            switch st.padMode[side.rawValue] {
            case .hotcue:
                let t = st.value(Address(ch, .note, Catalog.Note.hotcue + n)) ?? 0
                return Pad(label: "\(p + 1)", color: Palette.token(t), on: t > 0)
            case .sections:
                // Djay sends a section's colour over MIDI, not its name.
                let t = st.value(Address(ch, .note, Catalog.Note.section + n)) ?? 0
                return Pad(label: "PHRASE \(p + 1)", color: Palette.token(t), on: t > 0, short: "PHR \(p + 1)")
            case .loop:
                let label = Catalog.autoLoopSizes[p].replacingOccurrences(of: "025", with: "1/4")
                    .replacingOccurrences(of: "05", with: "1/2")
                return Pad(label: label, color: Palette.green, on: note(Catalog.Note.autoLoop + n))
            case .stems:
                let stem = ["DRUMS", "BASS", "INST", "VOCAL"][p % 4]
                return Pad(label: "\(p < 4 ? "MUTE" : "SOLO") \(stem)", color: p < 4 ? Palette.orange : Palette.blue,
                           on: note(Catalog.Note.stems + n))
            case .sampler where fxPads:
                return Pad(label: "FX \(p + 1)", color: Palette.text, on: st.isOn(Address(fxCh, .note, Catalog.Note.sampler + n)))
            case .sampler:
                return Pad(label: "S\(p + 1)", color: RGB(140, 60, 240), on: note(Catalog.Note.sampler + n))
            }
        }
        loaded = flag(Address(info, .note, Catalog.Info.loaded + i))
        // djay's echo of play/pause, as on the PLAY button; its `playing`
        // output is sent once at load and never again.
        playing = note(Catalog.Note.play)
        key = st.value(Address(ch, .cc, Catalog.Info.key)).flatMap(Catalog.keyLabel)
        if let pos = st.value(Address(ch, .cc, Catalog.Info.tempo)),
           let range = st.value(Address(info, .cc, Catalog.Info.tempoRange)).flatMap(Catalog.tempoRange) {
            tempo = Tempo(percent: (Double(pos) - 63.5) / 63.5 * Double(range), range: range)
        } else {
            tempo = nil
        }
        loopSize = single(Catalog.Info.loop, Catalog.loopIntervals)
        looping = note(Catalog.Note.loopPush)
        fx = note(Catalog.Note.fxActive)
        fxSlots = (0..<3).map { note(Catalog.Note.fxEnable + UInt8($0)) }
        let knob = { (cc: UInt8) in st.value(Address(ch, .cc, cc)).map { Double($0) / 127 } }
        fxParameters = (0..<3).map { knob(Catalog.CC.fxParameter + UInt8($0)) }
        fxWetDry = knob(Catalog.CC.fxWetDry)
        meter = st.value(Address(info, .cc, Catalog.Info.meter + i)) ?? 0
        progress = st.value(Address(ch, .cc, Catalog.Info.progress)).map { Double($0) / 127 }
        synced = note(Catalog.Note.sync)
        master = st.isOn(Address(Catalog.shiftChannel(deck), .note, Catalog.Note.sync))
        neuralMix = note(Catalog.Note.stemEQ)
        shift = st.shift[side.rawValue]
        themePicker = side == .left && st.themePicker
    }
}

public struct RGB: Equatable, Sendable {
    public var r, g, b: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { (self.r, self.g, self.b) = (r, g, b) }
}

enum Palette {
    static let background = RGB(8, 8, 12)
    static let panel = RGB(28, 28, 36)
    static let text = RGB(235, 235, 240)
    static let muted = RGB(120, 120, 135)
    static let green = RGB(40, 210, 90)
    static let orange = RGB(255, 140, 20)
    static let blue = RGB(40, 120, 255)
    static let red = RGB(230, 30, 30)

    /// A/B white, C/D blue, like the DECK button.
    static func deck(_ deck: Int) -> RGB { deck <= 2 ? RGB(230, 230, 230) : blue }

    static func token(_ t: UInt8) -> RGB {
        switch t {
        case 1: RGB(230, 30, 30)
        case 2: RGB(255, 120, 0)
        case 3: RGB(30, 90, 255)
        case 4: RGB(250, 210, 0)
        case 5: RGB(30, 200, 60)
        case 6: RGB(240, 60, 150)
        case 7: RGB(0, 200, 230)
        case 8: RGB(140, 60, 240)
        case 9: RGB(230, 230, 230)
        default: panel
        }
    }
}
