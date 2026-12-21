/// Every MIDI address the bridge uses and the Djay action bound to it: the
/// bridge sends on these addresses and `DjayMapping` writes them for Djay.
/// They match the Rust bridge, so Djay mappings made for it keep working.
///
/// Channels are 0-based: decks 1-4 on 0-3, mixer 4, Djay state 6, decks with
/// Shift 8-11, unassigned controls 15 (free for MIDI learn in Djay).
public enum Catalog {
    public static let mixerChannel: UInt8 = 4
    public static let infoChannel: UInt8 = 6
    public static let genericChannel: UInt8 = 15
    public static func deckChannel(_ deck: Int) -> UInt8 { UInt8(deck - 1) }
    public static func shiftChannel(_ deck: Int) -> UInt8 { UInt8(deck + 7) }

    public enum Note {
        public static let play: UInt8 = 0
        public static let cue: UInt8 = 1
        public static let sync: UInt8 = 2
        public static let flux: UInt8 = 4
        public static let loopPush: UInt8 = 6
        public static let browsePush: UInt8 = 9
        public static let back: UInt8 = 10
        public static let view: UInt8 = 11
        public static let previousSection: UInt8 = 13  // Shift: first section
        public static let nextSection: UInt8 = 14
        public static let resetSpeed: UInt8 = 16  // Shift channel
        public static let stemEQ: UInt8 = 20
        public static let instantFxHold: UInt8 = 21  // djay's echo of the Instant FX HOLD switch
        public static let fxActive: UInt8 = 32
        public static let fxEnable: UInt8 = 33  // 33-35
        public static let hotcue: UInt8 = 40  // 40-47
        public static let sampler: UInt8 = 48  // 48-55
        public static let stems: UInt8 = 56  // 56-63: mute 1-4, solo 1-4
        public static let autoLoop: UInt8 = 64  // 64-71
        public static let section: UInt8 = 72  // 72-79, Djay 6 song sections
    }

    public enum CC {
        public static let speed: UInt8 = 0
        public static let loopSize: UInt8 = 1
        public static let beatJump: UInt8 = 2
        public static let browse: UInt8 = 3
        public static let pitchBend: UInt8 = 4
        public static let seek: UInt8 = 6
        public static let jumpSize: UInt8 = 7
        public static let fxWetDry: UInt8 = 31
        public static let fxParameter: UInt8 = 32  // 32-34
    }

    public enum Mixer {
        public static let gain: UInt8 = 0  // CC 0-3
        public static let eq: UInt8 = 4  // CC 4-15: high, mid, low per deck
        public static let volume: UInt8 = 16  // CC 16-19
        public static let crossfader: UInt8 = 20
        public static let filter: UInt8 = 21  // CC 21-24
        public static let cue: UInt8 = 0  // notes 0-3
        public static let quantize: UInt8 = 8  // note
    }

    /// Djay state sent back for the screens and LEDs.
    public enum Info {
        // On the info channel, one per deck:
        public static let meter: UInt8 = 0  // CC 0-3
        public static let loaded: UInt8 = 0  // notes 0-3
        public static let tempoRange: UInt8 = 8  // CC
        // On the deck channels:
        public static let loop: UInt8 = 90  // CC 90-111, one flag per loopIntervals
        public static let key: UInt8 = 112
        public static let tempo: UInt8 = 113
        public static let progress: UInt8 = 114
    }

    /// Pad sizes in LOOP pad mode, as Djay keyPath fragments.
    public static let autoLoopSizes = ["025", "05", "1", "2", "4", "8", "16", "32"]

    /// In CC order from `Info.loop`.
    public static let loopIntervals: [(String, String)] = [
        ("003125", "1/32"), ("00625", "1/16"), ("0125", "1/8"), ("025", "1/4"), ("05", "1/2"),
        ("1", "1"), ("2", "2"), ("4", "4"), ("8", "8"), ("16", "16"), ("32", "32"), ("64", "64"),
        ("128", "128"), ("033", "1/3"), ("075", "3/4"), ("1_5", "1.5"), ("3", "3"), ("6", "6"),
        ("9", "9"), ("12", "12"), ("5", "5"), ("7", "7"),
    ]

    /// Decks A/C use sampler bank 1, B/D bank 2.
    static func samplerBank(_ deck: Int) -> Int { deck % 2 == 1 ? 1 : 2 }

    public enum Control: Equatable, Sendable {
        case button
        case absolute(pickup: Bool, flipped: Bool)
        case relative(flipped: Bool)
    }

    public enum Feedback: Equatable, Sendable {
        case none
        /// Djay echoes on/off on the same address.
        case echo
        /// Djay echoes a colour token (0 off, 1-8 colours, 9 white).
        case padColor
        /// Djay echoes the value.
        case value
    }

    public struct Entry: Sendable {
        public let address: Address
        public let key: String
        public let control: Control
        public let feedback: Feedback
        /// The deck the entry belongs to (nil for the crossfader and quantize),
        /// so a rebound `turntable.` action lands on the same deck.
        public let deck: Int?

        public init(address: Address, key: String, control: Control, feedback: Feedback, deck: Int?) {
            self.address = address
            self.key = key
            self.control = control
            self.feedback = feedback
            self.deck = deck
        }
    }

    public static let entries: [Entry] = {
        var v: [Entry] = []
        var current: Int?
        func button(_ ch: UInt8, _ n: UInt8, _ key: String, _ fb: Feedback = .none) {
            v.append(Entry(address: Address(ch, .note, n), key: key, control: .button, feedback: fb, deck: current))
        }
        func absolute(_ ch: UInt8, _ n: UInt8, _ key: String, pickup: Bool = false) {
            v.append(Entry(address: Address(ch, .cc, n), key: key, control: .absolute(pickup: pickup, flipped: false),
                           feedback: .none, deck: current))
        }
        func relative(_ ch: UInt8, _ n: UInt8, _ key: String, flipped: Bool = false) {
            v.append(Entry(address: Address(ch, .cc, n), key: key, control: .relative(flipped: flipped), feedback: .none,
                           deck: current))
        }

        for deck in 1...4 {
            current = deck
            let ch = deckChannel(deck)
            let sh = shiftChannel(deck)
            func t(_ s: String) -> String { "turntable\(deck).\(s)" }

            button(ch, Note.play, t("playPause"), .echo)
            // Pre-Trigger: a playing deck stops at the end of its section, a paused one
            // starts on the next section boundary.
            button(sh, Note.play, t("playPauseScheduled"))
            button(ch, Note.cue, t("cuePositionOrJumpConsideringPlayState1"), .echo)
            button(sh, Note.cue, t("gotoZero"))
            button(ch, Note.sync, t("bpmSync"), .echo)
            button(sh, Note.sync, t("turntableIsSyncMaster"), .echo)
            button(ch, Note.flux, t("deckSlipToggle"), .echo)
            button(sh, Note.flux, t("deckSlip"))
            button(ch, Note.loopPush, t("autoLoopOnOff"), .echo)
            button(sh, Note.loopPush, t("reloop"))
            button(ch, Note.browsePush, "musicLibrary.load\(deck)")
            button(sh, Note.browsePush, "musicLibrary.togglePreview")
            button(ch, Note.back, "musicLibrary.libraryBack")
            button(ch, Note.view, "musicLibrary.toggleLibraryVisible")
            button(ch, Note.previousSection, t("jumpToPreviousSongSegment"))
            button(sh, Note.previousSection, t("gotoFirstSection"))
            button(ch, Note.nextSection, t("jumpToNextSongSegment"))
            button(ch, Note.stemEQ, t("toggleUnmixerEQMode"), .echo)
            // Not on any S5 control: here so djay reports its Instant FX HOLD
            // switch (on/off, also when changed in djay; seen 2026-12-09).
            button(ch, Note.instantFxHold, t("instantFxToggleMode"), .echo)

            // Tempo has no fader on the S5: the bridge steps Djay's absolute
            // speed from the last value Djay reported.
            v.append(Entry(address: Address(ch, .cc, CC.speed), key: t("speed"),
                           control: .absolute(pickup: false, flipped: true), feedback: .value, deck: deck))
            button(sh, Note.resetSpeed, t("resetSpeed"))

            relative(ch, CC.loopSize, t("autoLoopDurationRotary"))
            relative(sh, CC.loopSize, t("autoLoopMoveRotary"))
            relative(ch, CC.beatJump, t("skipRotary"))
            relative(ch, CC.browse, "musicLibrary.libraryRotary", flipped: true)
            relative(sh, CC.browse, "musicLibrary.sourceRotary", flipped: true)
            relative(ch, CC.pitchBend, t("pitchBendMove"))
            relative(ch, CC.seek, t("jogSeekMove"))
            relative(ch, CC.jumpSize, t("skipDurationRotary"))

            button(ch, Note.fxActive, t("fxActive"), .echo)
            for i in 0..<3 {
                let n = UInt8(i)
                button(ch, Note.fxEnable + n, t("fx\(i + 1)Enabled"), .echo)
                // fxNSelect needs the effect's name, which a note can't carry.
                button(sh, Note.fxEnable + n, t("fx\(i + 1)SelectNext"))
                absolute(ch, CC.fxParameter + n, t("fx\(i + 1)ParameterValue"), pickup: true)
            }
            absolute(ch, CC.fxWetDry, t("fxWetDryValue"), pickup: true)

            for i in 0..<8 {
                let n = UInt8(i)
                button(ch, Note.hotcue + n, t("cueOrJumpIfAlreadySet\(i + 1)"), .padColor)
                button(sh, Note.hotcue + n, t("clearCuePoint\(i + 1)"))
                button(ch, Note.sampler + n,
                       "sampler.turntable\(samplerBank(deck)).player\(i + 1).playingConsideringHoldSetting", .echo)
                // Shift: djay's Instant FX pads (Landing, Echo Out…); djay echoes on/off.
                button(sh, Note.sampler + n, t("instantFx\(i + 1)"), .echo)
                button(ch, Note.autoLoop + n, t("autoLoop\(autoLoopSizes[i])BeatInterval"), .echo)
                button(ch, Note.section + n, t("jumpToSegment8_\(i + 1)"), .padColor)
                button(sh, Note.section + n, t("toggleScheduleJumpToSegment8_\(i + 1)"))
            }
            for s in 0..<4 {
                button(ch, Note.stems + UInt8(s), t("unmixerFourTrackChannel\(s + 1)Muted"), .echo)
                button(ch, Note.stems + 4 + UInt8(s), t("unmixerFourTrackChannel\(s + 1)Solo"), .echo)
                // Shift: pre-trigger, at the next phrase. djay blinks a queued solo
                // on the plain solo's echo; its mute has no such state to echo.
                button(sh, Note.stems + UInt8(s), t("unmixerFourTrackChannel\(s + 1)ScheduleActive"))
                button(sh, Note.stems + 4 + UInt8(s), t("unmixerFourTrackChannel\(s + 1)ScheduleSolo"))
            }
        }

        let m = mixerChannel
        for deck in 1...4 {
            current = deck
            let i = UInt8(deck - 1)
            func t(_ s: String) -> String { "turntable\(deck).\(s)" }
            absolute(m, Mixer.gain + i, t("gain"))
            absolute(m, Mixer.eq + i * 3, t("highEQ"))
            absolute(m, Mixer.eq + i * 3 + 1, t("midEQ"))
            absolute(m, Mixer.eq + i * 3 + 2, t("lowEQ"))
            absolute(m, Mixer.volume + i, "mixer.lineVolume\(deck)")
            absolute(m, Mixer.filter + i, t("filter"))
            button(m, Mixer.cue + i, "mixer.monitorActive\(deck)", .echo)
        }
        current = nil
        absolute(m, Mixer.crossfader, "mixer.crossfade")
        button(m, Mixer.quantize, "application.quantizeToggle", .echo)
        return v
    }()

    public struct Output: Sendable {
        public let address: Address
        public let key: String
        /// Continuous values need Djay's `controlType = control`.
        public let continuous: Bool
    }

    /// Djay state that isn't tied to a control.
    public static let outputs: [Output] = {
        var v: [Output] = []
        func out(_ a: Address, _ key: String, continuous: Bool) { v.append(Output(address: a, key: key, continuous: continuous)) }
        for deck in 1...4 {
            let i = UInt8(deck - 1)
            let ch = deckChannel(deck)
            out(Address(infoChannel, .cc, Info.meter + i), "turntable\(deck).monoMeter", continuous: true)
            out(Address(infoChannel, .note, Info.loaded + i), "turntable\(deck).song.loadingSuccess", continuous: false)
            for (k, (frag, _)) in loopIntervals.enumerated() {
                out(Address(ch, .cc, Info.loop + UInt8(k)), "turntable\(deck).autoLoop\(frag)BeatIntervalActive", continuous: false)
            }
            out(Address(ch, .cc, Info.key), "turntable\(deck).displayKeyIndex", continuous: true)
            out(Address(ch, .cc, Info.tempo), "turntable\(deck).effects.tempo.currentValue", continuous: true)
            out(Address(ch, .cc, Info.progress), "turntable\(deck).display.songProgress", continuous: true)
        }
        out(Address(infoChannel, .cc, Info.tempoRange), "userDefaults.DJTempoSliderRange", continuous: true)
        return v
    }()

    /// Djay `displayKeyIndex` values as Camelot keys.
    public static func keyLabel(_ value: UInt8) -> String? {
        let keys: [UInt8: String] = [
            5: "8B", 10: "8A", 15: "3B", 20: "3A", 25: "10B", 30: "10A",
            36: "5B", 41: "5A", 46: "12B", 51: "12A", 56: "7B", 61: "7A",
            66: "2B", 71: "2A", 76: "9B", 81: "9A", 86: "4B", 91: "4A",
            97: "11B", 102: "11A", 107: "6B", 112: "6A", 117: "1B", 122: "1A",
        ]
        return keys[value]
    }

    /// djay's colour for a Camelot key, the same for A and B: round the
    /// wheel from mint (1) through yellow, orange, red, purple and blue to
    /// cyan (12). 1, 4-6, 9, 10 and 12 are sampled from djay's library; the
    /// rest are between their neighbours' hues.
    public static func keyColor(_ key: String) -> RGB? {
        guard let n = Int(key.dropLast()), (1...12).contains(n) else { return nil }
        return [
            RGB(107, 226, 166), RGB(104, 227, 95), RGB(175, 230, 80), RGB(235, 198, 68),
            RGB(241, 154, 55), RGB(236, 98, 42), RGB(235, 66, 94), RGB(227, 68, 193),
            RGB(155, 56, 222), RGB(97, 74, 233), RGB(85, 141, 224), RGB(95, 207, 215),
        ][n - 1]
    }

    /// Djay tempo slider range value as ±percent.
    public static func tempoRange(_ value: UInt8) -> Int? {
        [5: 4, 8: 6, 10: 8, 13: 10, 20: 16, 32: 25, 64: 50, 95: 75][value]
    }
}
