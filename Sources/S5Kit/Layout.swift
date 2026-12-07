/// The Traktor Kontrol S5's HID layout.
///
/// Input bits and LED offsets follow Serveny's S5 notes
/// (github.com/Serveny/mixxx-traktor-s5-mapping, docs/hid-reports.md), checked
/// control by control on a real unit. Input byte numbers here are Serveny's,
/// which leave out the report ID; `Input.byte` adds it back.
///
/// The mixer's physical column order is C A B D; names use the deck letter.
public enum S5Layout {
    public static let vendorID = 0x17CC
    public static let productID = 0x1420

    /// Report 1: buttons, touches, encoders, touchstrips (30 bytes with its ID).
    public static let controlsReportID: UInt8 = 1
    public static let controlsReportLength = 30
    /// Report 2: knobs and faders, 12-bit (79 bytes with its ID).
    public static let analogReportID: UInt8 = 2
    public static let analogReportLength = 79

    public enum Kind: Sendable { case button, touch }

    public struct Bit: Sendable {
        public let name: String
        public let kind: Kind
        /// Byte in the report, report ID at 0.
        public let byte: Int
        public let mask: UInt8
    }

    public struct Encoder: Sendable {
        public let name: String
        public let byte: Int
        /// The 4-bit counter's low bit: 0 or 4.
        public let shift: Int
    }

    public struct Value: Sendable {
        public let name: String
        /// Little-endian low byte, report ID at 0; the high byte follows.
        public let byte: Int
        public let max: Int
    }

    public static let bits: [Bit] = {
        let buttons: [(String, Int, Int)] = [
            ("mixer_snap", 4, 0), ("mixer_fx_a_left", 4, 1), ("mixer_fx_c_right", 4, 2), ("mixer_fx_c_left", 4, 3),
            ("mixer_cue_c", 4, 4), ("mixer_filter_on_c", 4, 5), ("mixer_fx_a_right", 4, 6), ("mixer_quantize", 4, 7),
            ("mixer_cue_a", 5, 0), ("mixer_filter_on_a", 5, 1),
            ("left_fx_1", 5, 2), ("left_fx_3", 5, 3), ("left_fx_4", 5, 4), ("left_fx_2", 5, 5),
            ("left_back", 6, 0), ("left_browse_push", 6, 1), ("left_perf_mode_2", 6, 2), ("left_display_3", 6, 3),
            ("left_view", 6, 4), ("left_display_4", 6, 5), ("left_loop_push", 6, 6), ("left_deck", 6, 7),
            ("left_perf_mode_1", 7, 0), ("left_display_1", 7, 1), ("left_settings", 7, 6), ("left_display_2", 7, 7),
            ("left_pad_8", 8, 0), ("left_pad_6", 8, 1), ("left_play", 8, 2), ("left_sync", 8, 3),
            ("left_shift", 8, 4), ("left_cue", 8, 5), ("left_pad_5", 8, 6), ("left_pad_7", 8, 7),
            ("left_flux", 9, 0), ("left_freeze", 9, 1), ("left_pad_4", 9, 2), ("left_pad_2", 9, 3),
            ("left_pad_1", 9, 4), ("left_pad_3", 9, 5), ("left_hotcue", 9, 6), ("left_remix", 9, 7),
            ("mixer_filter_on_b", 10, 2), ("mixer_aux_toggle", 10, 3), ("mixer_cue_d", 10, 4), ("mixer_cue_b", 10, 5),
            ("mixer_filter_on_d", 10, 6), ("tempo_push", 10, 7),
            ("mixer_aux", 11, 0), ("right_sync", 11, 1), ("right_cue", 11, 2), ("right_shift", 11, 4), ("right_play", 11, 5),
            ("mixer_fx_b_left", 12, 0), ("mixer_fx_b_right", 12, 1), ("mixer_fx_d_left", 12, 2), ("mixer_fx_d_right", 12, 3),
            ("right_settings", 12, 4), ("right_display_1", 12, 5), ("right_display_2", 12, 6), ("right_perf_mode_1", 12, 7),
            ("right_fx_1", 13, 0), ("right_fx_2", 13, 1), ("right_fx_3", 13, 2), ("right_fx_4", 13, 3),
            ("right_browse_push", 14, 0), ("right_back", 14, 1), ("right_deck", 14, 2), ("right_loop_push", 14, 3),
            ("right_flux", 15, 0), ("right_pad_3", 15, 1), ("right_pad_6", 15, 2), ("right_pad_1", 15, 3),
            ("right_pad_5", 15, 4), ("right_pad_2", 15, 5), ("right_pad_7", 15, 6), ("right_remix", 15, 7),
            ("right_hotcue", 16, 0), ("right_perf_mode_2", 16, 1), ("right_display_3", 16, 2), ("right_pad_8", 16, 3),
            ("right_pad_4", 16, 4), ("right_view", 16, 5), ("right_display_4", 16, 6), ("right_freeze", 16, 7),
        ]
        let touches: [(String, Int, Int)] = [
            ("left_fx_dial_4_touch", 3, 0), ("left_fx_dial_3_touch", 3, 1), ("left_fx_dial_2_touch", 3, 2),
            ("left_fx_dial_1_touch", 3, 3), ("right_fx_dial_4_touch", 3, 4), ("right_fx_dial_3_touch", 3, 5),
            ("right_fx_dial_2_touch", 3, 6), ("right_fx_dial_1_touch", 3, 7),
            ("left_browse_touch", 13, 4), ("left_loop_touch", 13, 5),
            ("right_browse_touch", 13, 6), ("right_loop_touch", 13, 7),
        ]
        return buttons.map { Bit(name: $0.0, kind: .button, byte: $0.1 + 1, mask: 1 << $0.2) }
            + touches.map { Bit(name: $0.0, kind: .touch, byte: $0.1 + 1, mask: 1 << $0.2) }
    }()

    public static let encoders: [Encoder] = [
        Encoder(name: "left_browse", byte: 1, shift: 0), Encoder(name: "left_loop_encoder", byte: 1, shift: 4),
        Encoder(name: "right_browse", byte: 2, shift: 0), Encoder(name: "right_loop_encoder", byte: 2, shift: 4),
        Encoder(name: "tempo_encoder", byte: 3, shift: 0),
    ]

    /// 10-bit finger position, 0 when nothing touches the strip.
    public static let strips: [Value] = [
        Value(name: "left_touchstrip", byte: 20, max: 1023), Value(name: "right_touchstrip", byte: 26, max: 1023),
    ]

    public static let analog: [Value] = {
        var v: [(String, Int)] = [
            ("mixer_fader_a", 0), ("mixer_fader_b", 2), ("mixer_fader_c", 4), ("mixer_fader_d", 6),
            ("crossfader", 8), ("master_volume", 10), ("booth_volume", 12), ("phones_mix", 14), ("phones_volume", 16),
        ]
        for (deck, base) in zip(["a", "b", "c", "d"], [18, 28, 38, 48]) {
            for (i, knob) in ["gain", "eq_hi", "eq_mid", "eq_low", "filter"].enumerated() {
                v.append(("mixer_\(knob)_\(deck)", base + 2 * i))
            }
        }
        for (side, base) in [("left", 58), ("right", 66)] {
            for i in 0..<4 { v.append(("\(side)_fx_dial_\(i + 1)", base + 2 * i)) }
        }
        return v.map { Value(name: $0.0, byte: $0.1 + 1, max: 4095) }
    }()

    /// Every input name, for stable generic MIDI addresses.
    public static var inputNames: [String] {
        bits.map(\.name) + encoders.map(\.name) + strips.map(\.name) + analog.map(\.name)
    }

    // MARK: LEDs

    /// Output report IDs; buffers below exclude the ID byte.
    public static let leftDeckReportID: UInt8 = 0x80
    public static let rightDeckReportID: UInt8 = 0x81
    public static let mixerReportID: UInt8 = 0x82
    public static let deckLEDLength = 104
    public static let mixerLEDLength = 73

    /// Per deck side. Two-byte buttons have two colours; `_a` is the main one.
    public static let deckLEDs: [String: Int] = [
        "fx_1": 24, "fx_2": 25, "fx_3": 26, "fx_4": 27,
        "settings": 28, "display_1": 29, "display_2": 30, "perf_mode_1": 31,
        "view": 32, "display_3": 33, "display_4": 34, "perf_mode_2": 35, "back": 36,
        "deck_a": 38, "deck_b": 39, "loop_a": 40, "loop_b": 41,
        "hotcue_a": 42, "hotcue_b": 43, "freeze_a": 44, "freeze_b": 45, "remix_a": 46, "remix_b": 47,
        "flux": 48, "shift": 49, "sync_a": 50, "sync_b": 51, "cue": 52, "play": 53,
    ]
    /// Pad n (0-7) is RGB at 3n, 3n+1, 3n+2.
    public static func padLED(_ n: Int) -> Int { 3 * n }
    public static let touchstripBlueLED = 54
    public static let touchstripRedLED = 79
    public static let touchstripLEDCount = 25

    public static let mixerLEDs: [String: Int] = [
        "fx_c_left": 0, "fx_c_right": 1, "fx_a_left": 2, "fx_a_right": 3,
        "snap": 4, "quantize": 5, "fx_b_left": 6, "fx_b_right": 7, "fx_d_left": 8, "fx_d_right": 9,
        "filter_on_c": 10, "filter_on_a": 11, "filter_on_b": 12, "filter_on_d": 13,
        "cue_c": 14, "cue_a": 15, "aux": 16, "cue_b": 17, "cue_d": 18,
        "clip_l": 63, "clip_r": 64,
    ]
    /// Channel level meters, 11 LEDs each from the bottom.
    public static let meterLEDs: [String: Int] = ["c": 19, "a": 30, "b": 41, "d": 52]
    public static let meterLEDCount = 11

    // MARK: Screens

    public static let screenWidth = 480
    public static let screenHeight = 272
}
