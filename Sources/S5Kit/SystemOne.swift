/// djay's feed for the screens of a Rane SYSTEM ONE: protobuf messages
/// (`remotehostscreen.v1`, whose schema is in djay's binary) packed 7 bits to
/// a byte into SysEx, split across numbered fragments. djay sends it to a
/// MIDI port named like the SYSTEM ONE's once that port answers its hello.
/// Framing after Kyle Awayan's proof of concept (MIT):
/// github.com/kyleawayan/djay-pro-bridge/tree/poc/system-one-telemetry
public enum SystemOne {
    /// The port djay looks for.
    public static let portName = "Rane SYSTEM ONE Port 2"

    /// A protobuf field's value as it is on the wire.
    public enum Value: Equatable, Sendable {
        case int(UInt64)
        case bytes([UInt8])
        case fixed64(UInt64)
        case fixed32(UInt32)

        public var int: UInt64? { if case let .int(n) = self { n } else { nil } }
        public var double: Double? { if case let .fixed64(b) = self { Double(bitPattern: b) } else { nil } }
        public var float: Float? { if case let .fixed32(b) = self { Float(bitPattern: b) } else { nil } }
        public var text: String? { if case let .bytes(b) = self { String(bytes: b, encoding: .utf8) } else { nil } }
    }

    /// Protobuf's fields in order; nil when they don't parse.
    public static func fields(_ bytes: [UInt8]) -> [(UInt64, Value)]? {
        var i = 0
        func varint() -> UInt64? {
            var result: UInt64 = 0
            for shift in stride(from: 0, to: 64, by: 7) {
                guard i < bytes.count else { return nil }
                let b = bytes[i]
                i += 1
                result |= UInt64(b & 0x7F) << shift
                if b < 0x80 { return result }
            }
            return nil
        }
        func take(_ n: Int) -> [UInt8]? {
            guard n >= 0, n <= bytes.count - i else { return nil }
            defer { i += n }
            return Array(bytes[i..<i + n])
        }
        func little<T: FixedWidthInteger>(_ b: [UInt8]) -> T { b.reversed().reduce(T.zero) { $0 << 8 | T($1) } }
        var out: [(UInt64, Value)] = []
        while i < bytes.count {
            guard let tag = varint(), tag >> 3 > 0 else { return nil }
            switch tag & 7 {
            case 0: guard let v = varint() else { return nil }; out.append((tag >> 3, .int(v)))
            case 1: guard let b = take(8) else { return nil }; out.append((tag >> 3, .fixed64(little(b))))
            case 2: guard let n = varint(), let b = take(Int(clamping: n)) else { return nil }; out.append((tag >> 3, .bytes(b)))
            case 5: guard let b = take(4) else { return nil }; out.append((tag >> 3, .fixed32(little(b))))
            default: return nil
            }
        }
        return out
    }

    /// 7-bit SysEx data back to bytes, least significant bits first.
    public static func unpack(_ data: some Sequence<UInt8>) -> [UInt8] {
        var out: [UInt8] = [], acc: UInt32 = 0, bits = 0
        for b in data {
            acc |= UInt32(b & 0x7F) << bits
            bits += 7
            if bits >= 8 {
                out.append(UInt8(acc & 0xFF))
                acc >>= 8
                bits -= 8
            }
        }
        return out
    }

    public static func pack(_ bytes: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [], acc: UInt32 = 0, bits = 0
        for b in bytes {
            acc |= UInt32(b) << bits
            bits += 8
            while bits >= 7 {
                out.append(UInt8(acc & 0x7F))
                acc >>= 7
                bits -= 7
            }
        }
        if bits > 0 { out.append(UInt8(acc & 0x7F)) }
        return out
    }

    /// A whole message as one SysEx body (without F0 and F7): one fragment of one.
    public static func sysex(_ message: [UInt8]) -> [UInt8] { [0x70, 0, 0, 1, 0] + pack(message) }

    static func varint(_ v: UInt64) -> [UInt8] {
        var out: [UInt8] = [], v = v
        while v >= 0x80 { out.append(UInt8(v & 0x7F) | 0x80); v >>= 7 }
        return out + [UInt8(v)]
    }

    /// Message `kind` to djay, its fields given as (number, value) varints.
    public static func message(_ kind: UInt64, _ fields: [(UInt64, UInt64)]) -> [UInt8] {
        let body = fields.flatMap { varint($0.0 << 3) + varint($0.1) }
        return sysex(varint(kind << 3 | 2) + varint(UInt64(body.count)) + body)
    }

    /// How much djay may keep on the device: playlist and track rows, album
    /// art and icons. djay's own default holds 20 covers for 60 rows and
    /// keeps swapping them, so covers flicker.
    public static func deviceConfig(rows: UInt64, covers: UInt64) -> [UInt8] {
        message(4, [(1, rows), (2, rows), (3, covers), (4, 64)])
    }

    /// Asks djay for the library's rows from `row` on.
    public static func libraryViewport(_ row: Int) -> [UInt8] { message(81, [(1, UInt64(max(0, row)))]) }

    /// Our answer to djay's hello, after which it starts sending.
    public static func keepAlive(app: String, version: String) -> [UInt8] {
        func string(_ field: UInt8, _ s: String) -> [UInt8] { [field << 3 | 2, UInt8(s.utf8.count)] + Array(s.utf8) }
        let body = string(1, app) + string(2, version)
        return sysex([0x0A, UInt8(body.count)] + body)
    }

    /// Puts fragments back together into messages: each is the outer
    /// `HybridModeMessage`, one field whose number says what it is.
    public struct Reassembler: Sendable {
        private var data: [UInt8] = []
        private var next = 0, count = 0

        public init() {}

        /// One SysEx body (without F0 and F7); a message when it completes one.
        public mutating func add(_ body: [UInt8]) -> (kind: UInt64, fields: [(UInt64, Value)])? {
            guard body.count >= 5, body[0] == 0x70 else { return nil }
            let index = Int(body[1]) | Int(body[2]) << 7, total = Int(body[3]) | Int(body[4]) << 7
            if index == 0 {
                data = []
                next = 0
                count = total
            }
            guard index == next, total == count, total > 0 else {
                data = []
                next = 0
                return nil
            }
            data += body.dropFirst(5)
            next += 1
            guard next == count else { return nil }
            defer { data = []; next = 0 }
            guard let outer = SystemOne.fields(SystemOne.unpack(data)), outer.count == 1,
                  case let .bytes(inner) = outer[0].1, let fields = SystemOne.fields(inner) else { return nil }
            return (outer[0].0, fields)
        }
    }
}

extension SystemOne {
    /// A message as one line for the log: its name and fields by name, text
    /// quoted, numbers as numbers, nested messages in braces, other bytes by size.
    public static func describe(_ kind: UInt64, _ fields: [(UInt64, Value)]) -> String {
        let known = messages[kind]
        return ([known?.name ?? "message\(kind)"] + fields.map { n, v in "\(known?.fields[n] ?? "\(n)")=\(describe(v))" })
            .joined(separator: " ")
    }

    private static func describe(_ v: Value, depth: Int = 0) -> String {
        switch v {
        case let .int(n): return "\(n)"
        case let .fixed64(b): return "\(Double(bitPattern: b))"
        case let .fixed32(b): return "\(Float(bitPattern: b))"
        case let .bytes(b):
            if b.count <= 300, let s = String(bytes: b, encoding: .utf8), !s.unicodeScalars.contains(where: { $0.value < 0x20 }) {
                return "\"\(s)\""
            }
            if depth < 2, b.count <= 2000, let inner = fields(b), !inner.isEmpty {
                return "{" + inner.map { "\($0.0)=\(describe($0.1, depth: depth + 1))" }.joined(separator: " ") + "}"
            }
            return "<\(b.count) bytes>"
        }
    }
}
