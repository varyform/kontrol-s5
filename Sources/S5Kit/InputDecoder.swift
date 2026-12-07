/// A change on one of the S5's controls.
public enum ControlEvent: Equatable, Sendable {
    case button(String, pressed: Bool)
    case touch(String, touched: Bool)
    /// Detents turned since the last report; positive is clockwise.
    case encoder(String, delta: Int)
    /// 0...1
    case value(String, Double)
}

/// Turns raw input reports into control events by comparing each report with
/// the previous one of its kind.
public struct InputDecoder: Sendable {
    private var lastControls: [UInt8]?
    private var lastAnalog: [UInt8]?

    public init() {}

    /// `report` starts with its report ID.
    public mutating func decode(_ report: [UInt8]) -> [ControlEvent] {
        guard let id = report.first else { return [] }
        if id == S5Layout.controlsReportID, report.count >= S5Layout.controlsReportLength {
            defer { lastControls = report }
            return decodeControls(report, previous: lastControls)
        }
        if id == S5Layout.analogReportID, report.count >= S5Layout.analogReportLength {
            defer { lastAnalog = report }
            return decodeAnalog(report, previous: lastAnalog)
        }
        return []
    }

    private func decodeControls(_ r: [UInt8], previous: [UInt8]?) -> [ControlEvent] {
        var events: [ControlEvent] = []
        // Buttons held at start-up count as presses.
        let before = previous ?? [UInt8](repeating: 0, count: r.count)
        for bit in S5Layout.bits {
            let now = r[bit.byte] & bit.mask != 0
            guard now != (before[bit.byte] & bit.mask != 0) else { continue }
            switch bit.kind {
            case .button: events.append(.button(bit.name, pressed: now))
            case .touch: events.append(.touch(bit.name, touched: now))
            }
        }
        // Encoders are free-running 4-bit counters: only differences count.
        if let previous {
            for e in S5Layout.encoders {
                let now = Int(r[e.byte] >> e.shift) & 0xF
                let was = Int(previous[e.byte] >> e.shift) & 0xF
                var delta = (now - was) & 0xF
                if delta >= 8 { delta -= 16 }
                if delta != 0 { events.append(.encoder(e.name, delta: delta)) }
            }
        }
        for s in S5Layout.strips {
            let now = Self.word(r, s.byte, bits: 10)
            if now != Self.word(before, s.byte, bits: 10) {
                events.append(.value(s.name, Double(now) / Double(s.max)))
            }
        }
        return events
    }

    private func decodeAnalog(_ r: [UInt8], previous: [UInt8]?) -> [ControlEvent] {
        // The first report sends every position so Djay starts in step with the hardware.
        S5Layout.analog.compactMap { a in
            let now = Self.word(r, a.byte, bits: 12)
            if let previous, Self.word(previous, a.byte, bits: 12) == now { return nil }
            return .value(a.name, Double(now) / Double(a.max))
        }
    }

    static func word(_ r: [UInt8], _ at: Int, bits: Int) -> Int {
        (Int(r[at + 1]) << 8 | Int(r[at])) & ((1 << bits) - 1)
    }
}
