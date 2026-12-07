public enum MessageKind: Hashable, Sendable {
    case note, cc
}

/// A MIDI channel, message kind and note or controller number.
public struct Address: Hashable, Sendable, CustomStringConvertible {
    public let channel: UInt8
    public let kind: MessageKind
    public let number: UInt8

    public init(_ channel: UInt8, _ kind: MessageKind, _ number: UInt8) {
        self.channel = channel
        self.kind = kind
        self.number = number
    }

    public var description: String { "ch\(channel + 1) \(kind == .note ? "note" : "cc") \(number)" }
}

public struct MIDIMessage: Equatable, Sendable {
    public let address: Address
    public let value: UInt8

    public init(_ address: Address, _ value: UInt8) {
        self.address = address
        self.value = value
    }

    /// Note-on with velocity 0 is sent as note-off.
    public var bytes: [UInt8] {
        let status: UInt8
        switch address.kind {
        case .note: status = value == 0 ? 0x80 : 0x90
        case .cc: status = 0xB0
        }
        return [status | (address.channel & 0x0F), address.number & 0x7F, value & 0x7F]
    }

    /// Note on/off and control change from a MIDI 1.0 status and data bytes.
    public init?(status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        let ch = status & 0x0F
        switch status & 0xF0 {
        case 0x80: self.init(Address(ch, .note, d1), 0)
        case 0x90: self.init(Address(ch, .note, d1), d2)
        case 0xB0: self.init(Address(ch, .cc, d1), d2)
        default: return nil
        }
    }
}

/// Where the bridge sends MIDI.
public protocol MIDISink: AnyObject {
    func send(_ message: MIDIMessage)
}

public func to7(_ v: Double) -> UInt8 {
    UInt8((min(max(v, 0), 1) * 127).rounded())
}
