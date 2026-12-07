/// Messages for NI's hardware service (NIHardwareAgent), which draws on the
/// S5's screens for any client that registers with it and keeps working next
/// to NI's own software.
///
/// Every message is little-endian 32-bit words, sometimes followed by bytes.
/// The format was worked out by the Encdr project (github.com/RufusIbiza/Encdr);
/// this is an independent implementation of it.
public enum NIServiceMessages {
    /// Bootstrap ports, tried in order.
    public static let bootstrapPorts = ["com.native-instruments.NIHostIntegrationAgent", "NIHWMainHandler"]

    /// "true": the service's yes, which also opens every successful reply.
    public static let yes: UInt32 = 0x7472_7565

    static let clientKind: UInt32 = 0x4E69_4D32
    static let clientRole: UInt32 = 0x7072_6D79
    static let deviceConnect: UInt32 = 0x0344_7500
    static let instanceConnect: UInt32 = 0x0344_4900
    static let acknowledgePort: UInt32 = 0x0340_4300
    static let deviceStateRequest: UInt32 = 0x0344_7143
    static let display: UInt32 = 0x0364_7344
    static let deviceOn: UInt32 = 0x0344_4E2B
    static let deviceOff: UInt32 = 0x0344_4E2D
    /// Sent when this client gains or loses the hardware; `yes` or 0 follows.
    static let control: UInt32 = 0x0343_4E00

    static func words(_ w: [UInt32]) -> [UInt8] {
        w.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8 & 0xFF), UInt8($0 >> 16 & 0xFF), UInt8($0 >> 24)] }
    }

    static func cString(_ s: String) -> [UInt8] { Array(s.utf8) + [0] }

    public static func word(_ d: [UInt8], _ at: Int) -> UInt32? {
        guard at >= 0, at + 4 <= d.count else { return nil }
        return UInt32(d[at]) | UInt32(d[at + 1]) << 8 | UInt32(d[at + 2]) << 16 | UInt32(d[at + 3]) << 24
    }

    /// Register as a client of every device with this product ID.
    public static func connectDevice(productID: Int) -> [UInt8] {
        words([deviceConnect, UInt32(productID), clientKind, clientRole, 0])
    }

    /// Register as a client of one unit; the length counts the serial's NUL.
    public static func connectInstance(productID: Int, serial: String) -> [UInt8] {
        let s = cString(serial)
        return words([instanceConnect, UInt32(productID), clientKind, clientRole, UInt32(s.count)]) + s
    }

    /// Tells the service the name of the port we serve notifications on.
    public static func acknowledge(notificationPort name: String) -> [UInt8] {
        words([acknowledgePort, yes, 0, UInt32(name.utf8.count)]) + cString(name)
    }

    public static func requestDeviceState() -> [UInt8] { words([deviceStateRequest]) }

    /// Sent on an instance's request port before it draws; the replies carry nothing needed.
    public static func instanceSetup(productID: Int, client: String) -> [[UInt8]] {
        let name = cString(client)
        return [
            words([0x0356_6775, 0x4B65_7973]),
            words([0x0356_6775, 0x524B_6579]),
            words([0x0343_6753]),
            words([0x0349_734E, 0x7000_1006, 0xF6B2_4000, UInt32(name.count)]) + name,
            words([0x0344_674D, UInt32(productID)]),
            words([0x0343_4300, 0x7374_7274]),
            words([0x0349_7354, 0]),
            words([0x0343_6746]),
            words([0x0349_7374, yes]),
            words([0x0344_5200, 2]),
            words([0x0344_4100, 3, 0, 0x04E2_97B0]),
        ]
    }

    /// Wraps a screen frame (`ScreenFrame.encode`) for display 0 or 1.
    public static func display(_ index: Int, frame: [UInt8]) -> [UInt8] {
        let size = UInt32(S5Layout.screenWidth) << 16 | UInt32(S5Layout.screenHeight)
        return words([display, UInt32(index), 0, size, UInt32(frame.count)]) + frame
    }

    public struct Ports: Equatable, Sendable {
        public let request: String
        public let notification: String
    }

    /// A connect reply: `yes, len, request\0, len, notification\0`.
    public static func ports(fromReply d: [UInt8]) -> Ports? {
        guard word(d, 0) == yes, let requestLength = word(d, 4).map(Int.init) else { return nil }
        let requestEnd = 8 + requestLength
        guard let noteLength = word(d, requestEnd).map(Int.init), requestEnd + 4 + noteLength <= d.count else { return nil }
        func text(_ s: ArraySlice<UInt8>) -> String { String(decoding: s.prefix { $0 != 0 }, as: UTF8.self) }
        return Ports(request: text(d[8..<requestEnd]), notification: text(d[(requestEnd + 4)..<(requestEnd + 4 + noteLength)]))
    }

    public enum Notification: Equatable, Sendable {
        case device(present: Bool, serial: String)
        /// Whether this client has the hardware (false: NI's software took it).
        case control(Bool)
    }

    public static func notification(_ d: [UInt8]) -> Notification? {
        switch word(d, 0) {
        case deviceOn, deviceOff:
            guard let length = word(d, 12).map(Int.init), 16 + length <= d.count else { return nil }
            let serial = String(decoding: d[16..<(16 + length)].prefix { $0 != 0 }, as: UTF8.self)
            return .device(present: word(d, 0) == deviceOn, serial: serial)
        case control:
            return word(d, 4).map { .control($0 == yes) }
        default:
            return nil
        }
    }
}
