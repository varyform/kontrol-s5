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
    /// That button is down, and whether the theme picker is open with it.
    public var themeHeld = false
    public var themePicker = false
    /// Brightness steps asked for on the S5 (the right deck's top-left screen
    /// button: +1 is a step darker, with Shift −1 a step brighter).
    public var brightnessSteps = 0
    /// Each side's BROWSE knob: touched now, turns so far, and loads
    /// (pushes) so far; the app shows the library while it's in use.
    public var browseTouched = [false, false]
    public var browseTurns = [0, 0]
    public var browseLoads = [0, 0]

    public init() {}

    public func deck(_ side: Side) -> Int { layer[side.rawValue] }
    public func value(_ a: Address) -> UInt8? { feedback[a] }
    public func isOn(_ a: Address) -> Bool { (feedback[a] ?? 0) > 0 }
}
