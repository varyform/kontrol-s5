/// Turns S5 control events into Djay MIDI and keeps Djay's feedback for the
/// LEDs and screens.
///
/// The left side drives decks A/C (1/3), the right side B/D (2/4); DECK flips
/// the layer. Shift moves deck actions to the Shift channels.
public final class Bridge {
    public internal(set) var state = BridgeState()
    private let midi: MIDISink
    /// Unassigned controls get a stable address on the generic channel.
    private let generic: [String: UInt8]
    /// Where each held button's press went, so its release goes there too even
    /// if Shift, layer or pad mode changed meanwhile.
    private var held: [String: Address] = [:]
    /// BROWSE pushes the theme picker took, so their releases don't reach djay either.
    var pickerPushes: Set<String> = []
    private var stripLast: [Double?] = [nil, nil]
    /// Last absolute value sent per address, to skip repeats from knob jitter.
    private var sent: [Address: UInt8] = [:]

    /// Touchstrip travel (0...1) in relative ticks.
    static let stripBendScale = 200.0
    static let stripSeekScale = 600.0

    public init(midi: MIDISink, controlNames: [String] = S5Layout.inputNames) {
        self.midi = midi
        // Same numbering as the Rust bridge: position in sorted name order.
        let sorted = Array(Set(controlNames)).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        generic = Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1, UInt8($0 % 128)) })
    }

    public func handle(_ event: ControlEvent) {
        switch event {
        case let .button(name, pressed): onButton(name, pressed)
        case let .value(name, v): onValue(name, v)
        case let .encoder(name, delta): onEncoder(name, delta)
        case let .touch(name, touched):
            if let (side, control) = Self.split(name), control == "browse_touch" { state.browseTouched[side.rawValue] = touched }
        }
    }

    public func feedback(_ m: MIDIMessage) {
        state.feedback[m.address] = m.value
    }

    /// Forget what Djay reported, e.g. after the MIDI port was recreated.
    public func resetFeedback() {
        state.feedback = [:]
        sent = [:]
    }

    // MARK: Sending

    func send(_ a: Address, _ value: UInt8) {
        midi.send(MIDIMessage(a, value))
    }

    func sendAbsolute(_ a: Address, _ value: UInt8) {
        guard sent[a] != value else { return }
        sent[a] = value
        send(a, value)
    }

    /// Relative "rotary-64": 64 + delta, in chunks of at most ±63.
    func sendRelative(_ channel: UInt8, _ number: UInt8, _ delta: Int) {
        var left = delta
        while left != 0 {
            let step = max(-63, min(63, left))
            send(Address(channel, .cc, number), UInt8(64 + step))
            left -= step
        }
    }

    func press(_ name: String, _ pressed: Bool, _ a: Address) {
        if pressed {
            held[name] = a
            send(a, 127)
        } else {
            send(held.removeValue(forKey: name) ?? a, 0)
        }
    }

    func genericIndex(_ name: String) -> UInt8 { generic[name] ?? 127 }

    // MARK: Knobs, faders, touchstrips

    private func onValue(_ name: String, _ value: Double) {
        if let (side, control) = Self.split(name) {
            state.focus = side
            let ch = Catalog.deckChannel(state.deck(side))
            switch control {
            case "touchstrip": onStrip(side, value)
            case "fx_dial_1", "fx_dial_2", "fx_dial_3", "fx_dial_4":
                let k = UInt8(control.last!.wholeNumberValue! - 1)
                let a = Address(ch, .cc, k == 0 ? Catalog.CC.fxWetDry : Catalog.CC.fxParameter + k - 1)
                sendAbsolute(a, to7(value))
                // djay doesn't report FX knob values, so the screens show
                // where the S5's knobs last put them.
                state.feedback[a] = to7(value)
            default: sendAbsolute(Address(Catalog.genericChannel, .cc, genericIndex(name)), to7(value))
            }
            return
        }
        let m = Catalog.mixerChannel
        let v = to7(value)
        func deck(_ prefix: String) -> UInt8? {
            guard name.hasPrefix(prefix), let d = Self.deckNumber(name.dropFirst(prefix.count)) else { return nil }
            return UInt8(d - 1)
        }
        if let i = deck("mixer_fader_") {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.volume + i), v)
        } else if let i = deck("mixer_gain_") {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.gain + i), v)
        } else if let i = deck("mixer_eq_hi_") {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.eq + i * 3), v)
        } else if let i = deck("mixer_eq_mid_") {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.eq + i * 3 + 1), v)
        } else if let i = deck("mixer_eq_low_") {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.eq + i * 3 + 2), v)
        } else if let i = deck("mixer_filter_") {
            state.filterKnob[Int(i)] = value
            if state.filterOn[Int(i)] { sendFilter(Int(i) + 1) }
        } else if name == "crossfader" {
            sendAbsolute(Address(m, .cc, Catalog.Mixer.crossfader), v)
        } else if ["master_", "booth_", "phones_"].contains(where: name.hasPrefix) {
            // These are analog on the S5 itself; Djay doesn't need them.
        } else {
            sendAbsolute(Address(Catalog.genericChannel, .cc, genericIndex(name)), v)
        }
    }

    /// Finger movement bends pitch; with Shift it seeks.
    private func onStrip(_ side: Side, _ value: Double) {
        let i = side.rawValue
        guard value > 0 else {
            // The strip reports 0 when released; it has no touch bit.
            stripLast[i] = nil
            state.stripPosition[i] = nil
            return
        }
        state.stripPosition[i] = value
        guard let previous = stripLast[i] else {
            stripLast[i] = value
            return
        }
        let shift = state.shift[i]
        let delta = Int(((value - previous) * (shift ? Self.stripSeekScale : Self.stripBendScale)).rounded())
        guard delta != 0 else { return }
        stripLast[i] = value
        sendRelative(Catalog.deckChannel(state.deck(side)), shift ? Catalog.CC.seek : Catalog.CC.pitchBend, delta)
    }

    // MARK: Encoders

    private func onEncoder(_ name: String, _ delta: Int) {
        if let (side, control) = Self.split(name) {
            state.focus = side
            let deck = state.deck(side)
            let ch = state.shift[side.rawValue] ? Catalog.shiftChannel(deck) : Catalog.deckChannel(deck)
            switch control {
            case "browse":
                if pickerTurns(delta) { return }
                state.browseTurns[side.rawValue] += 1
                sendRelative(ch, Catalog.CC.browse, delta)
            case "loop_encoder": sendRelative(ch, Catalog.CC.loopSize, delta)
            default: sendRelative(Catalog.genericChannel, genericIndex(name), delta)
            }
        } else if name == "tempo_encoder" {
            nudgeSpeed(state.deck(state.focus), delta)
        } else {
            sendRelative(Catalog.genericChannel, genericIndex(name), delta)
        }
    }

    /// Step Djay's absolute speed from the last value it reported.
    private func nudgeSpeed(_ deck: Int, _ delta: Int) {
        let a = Address(Catalog.deckChannel(deck), .cc, Catalog.CC.speed)
        let next = UInt8(max(0, min(127, Int(state.feedback[a] ?? 64) + delta)))
        state.feedback[a] = next
        sent[a] = next
        send(a, next)
    }
}
