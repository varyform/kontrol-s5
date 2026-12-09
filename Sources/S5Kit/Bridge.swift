/// Turns S5 control events into Djay MIDI and keeps Djay's feedback for the
/// LEDs and screens.
///
/// The left side drives decks A/C (1/3), the right side B/D (2/4); DECK flips
/// the layer. Shift moves deck actions to the Shift channels.
public enum Side: Int, CaseIterable, Sendable {
    case left = 0, right = 1

    /// (primary, alternate) deck.
    public var decks: (Int, Int) { self == .left ? (1, 3) : (2, 4) }
}

public enum PadMode: Sendable {
    case hotcue, sections, loop, stems, sampler
}

public struct BridgeState: Sendable {
    public var layer = [1, 2]
    public var shift = [false, false]
    public var padMode: [PadMode] = [.hotcue, .hotcue]
    /// FILTER ON per deck A-D, emulated (Djay's filter is always live).
    public var filterOn = [true, true, true, true]
    public var filterKnob = [0.5, 0.5, 0.5, 0.5]
    /// Finger position on each touchstrip while touched.
    public var stripPosition: [Double?] = [nil, nil]
    /// The side last used, for the shared tempo encoder.
    public var focus = Side.left
    /// Last value Djay reported (or the bridge sent) per address.
    public var feedback: [Address: UInt8] = [:]
    /// AUX shows the visualizer on both screens; Shift+AUX asks for the next effect.
    public var visualizer = false
    public var visualizerSkips = 0
    /// Screen theme steps asked for on the S5 (the top-left screen button: +1,
    /// with Shift −1); the app applies and remembers them.
    public var themeSteps = 0
    /// Brightness steps asked for on the S5 (the right deck's top-left screen
    /// button: +1 is a step darker, with Shift −1 a step brighter).
    public var brightnessSteps = 0

    public init() {}

    public func deck(_ side: Side) -> Int { layer[side.rawValue] }
    public func value(_ a: Address) -> UInt8? { feedback[a] }
    public func isOn(_ a: Address) -> Bool { (feedback[a] ?? 0) > 0 }
}

public final class Bridge {
    public private(set) var state = BridgeState()
    private let midi: MIDISink
    /// Unassigned controls get a stable address on the generic channel.
    private let generic: [String: UInt8]
    /// Where each held button's press went, so its release goes there too even
    /// if Shift, layer or pad mode changed meanwhile.
    private var held: [String: Address] = [:]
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
        case .touch: break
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

    private func send(_ a: Address, _ value: UInt8) {
        midi.send(MIDIMessage(a, value))
    }

    private func sendAbsolute(_ a: Address, _ value: UInt8) {
        guard sent[a] != value else { return }
        sent[a] = value
        send(a, value)
    }

    /// Relative "rotary-64": 64 + delta, in chunks of at most ±63.
    private func sendRelative(_ channel: UInt8, _ number: UInt8, _ delta: Int) {
        var left = delta
        while left != 0 {
            let step = max(-63, min(63, left))
            send(Address(channel, .cc, number), UInt8(64 + step))
            left -= step
        }
    }

    private func press(_ name: String, _ pressed: Bool, _ a: Address) {
        if pressed {
            held[name] = a
            send(a, 127)
        } else {
            send(held.removeValue(forKey: name) ?? a, 0)
        }
    }

    private func genericIndex(_ name: String) -> UInt8 { generic[name] ?? 127 }

    // MARK: Buttons

    private static func split(_ name: String) -> (Side, String)? {
        if name.hasPrefix("left_") { return (.left, String(name.dropFirst(5))) }
        if name.hasPrefix("right_") { return (.right, String(name.dropFirst(6))) }
        return nil
    }

    private static func deckNumber(_ letter: Substring) -> Int? {
        ["a": 1, "b": 2, "c": 3, "d": 4][String(letter)]
    }

    private func onButton(_ name: String, _ pressed: Bool) {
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
        } else if name == "mixer_quantize" {
            press(name, pressed, Address(Catalog.mixerChannel, .note, Catalog.Mixer.quantize))
        } else {
            press(name, pressed, Address(Catalog.genericChannel, .note, genericIndex(name)))
        }
    }

    /// Djay's filter is always live (centre is off), so FILTER ON sends the
    /// centre when off and the knob when on.
    private func sendFilter(_ deck: Int) {
        let i = deck - 1
        let v = state.filterOn[i] ? state.filterKnob[i] : 0.5
        sendAbsolute(Address(Catalog.mixerChannel, .cc, Catalog.Mixer.filter + UInt8(i)), to7(v))
    }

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
            case "browse": sendRelative(ch, Catalog.CC.browse, delta)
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
