import Foundation
import S5Kit

/// A client of NI's hardware service (NIHardwareAgent) over Mach message
/// ports, registered for the S5's screens. Not thread-safe: use it from one
/// queue. Notifications arrive on their own queue and go to `onNotification`.
final class NIService {
    enum Failure: Error, CustomStringConvertible {
        case notRunning
        case refused(String)
        case noDevice
        case frameRejected
        case port(String)

        var description: String {
            switch self {
            case .notRunning: "NI's hardware service isn't running"
            case let .refused(step): "NI's hardware service refused \(step)"
            case .noDevice: "NI's hardware service doesn't see the S5"
            case .frameRejected: "another app has the screens"
            case let .port(name): "couldn't open the NI port \(name)"
            }
        }
    }

    private var remotes: [CFMessagePort] = []
    private var locals: [CFMessagePort] = []
    private var instance: CFMessagePort?
    private let notifications = DispatchQueue(label: "info.varyform.kontrols5.ni-notifications")
    private let lock = NSLock()
    private var serials: [String] = []
    private let serialArrived = DispatchSemaphore(value: 0)
    /// Called on the notification queue when this client gains (true) or loses
    /// (false) the hardware.
    var onControl: @Sendable (Bool) -> Void = { _ in }

    deinit { close() }

    func close() {
        for p in remotes + locals { CFMessagePortInvalidate(p) }
        remotes = []
        locals = []
        instance = nil
    }

    func connect(productID: Int) throws {
        close()
        guard let bootstrap = NIServiceMessages.bootstrapPorts.lazy.compactMap({ Self.remote($0) }).first else {
            throw Failure.notRunning
        }
        let name = CFMessagePortGetName(bootstrap) as String? ?? ""
        CFMessagePortInvalidate(bootstrap)

        // Device level: tells us the unit's serial number.
        let device = try register(bootstrapName: name, NIServiceMessages.connectDevice(productID: productID))
        _ = Self.request(device, NIServiceMessages.requestDeviceState(), timeout: 0.5)
        guard serialArrived.wait(timeout: .now() + 3) == .success, let serial = lock.withLock({ serials.first }) else {
            throw Failure.noDevice
        }

        // Instance level: the screens of that unit.
        let instance = try register(bootstrapName: name,
                                    NIServiceMessages.connectInstance(productID: productID, serial: serial))
        for message in NIServiceMessages.instanceSetup(productID: productID, client: "KontrolS5") {
            _ = Self.request(instance, message, timeout: 0.04)
        }
        self.instance = instance
    }

    /// Draws a screen frame on display 0 (left) or 1 (right).
    func draw(display: Int, frame: [UInt8]) throws {
        guard let instance, CFMessagePortIsValid(instance) else { throw Failure.port("instance") }
        guard let reply = Self.request(instance, NIServiceMessages.display(display, frame: frame), timeout: 1.5) else {
            throw Failure.port("instance")
        }
        guard NIServiceMessages.word(reply, 0) == NIServiceMessages.yes else { throw Failure.frameRejected }
    }

    // MARK: Ports

    private static func remote(_ name: String) -> CFMessagePort? {
        CFMessagePortCreateRemote(nil, name as CFString)
    }

    /// Sends one message; the reply, empty if none came, or nil on failure.
    private static func request(_ port: CFMessagePort, _ message: [UInt8], timeout: Double) -> [UInt8]? {
        let data = Data(message) as CFData
        var reply: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(port, 0, data, timeout, timeout, CFRunLoopMode.defaultMode.rawValue, &reply)
        let bytes = reply.map { [UInt8]($0.takeRetainedValue() as Data) } ?? []
        return status == kCFMessagePortSuccess ? bytes : nil
    }

    /// Registers on the bootstrap port, serves the notification port the
    /// service names and returns the request port.
    private func register(bootstrapName: String, _ message: [UInt8]) throws -> CFMessagePort {
        guard let bootstrap = Self.remote(bootstrapName) else { throw Failure.notRunning }
        defer { CFMessagePortInvalidate(bootstrap) }
        guard let reply = Self.request(bootstrap, message, timeout: 2), !reply.isEmpty else {
            throw Failure.refused("the connection")
        }
        guard let ports = NIServiceMessages.ports(fromReply: reply) else { throw Failure.refused("the connection") }
        try serve(ports.notification)
        var request: CFMessagePort?
        for _ in 0..<10 {
            request = Self.remote(ports.request)
            if request != nil { break }
            Thread.sleep(forTimeInterval: 0.2)
        }
        guard let request else { throw Failure.port(ports.request) }
        remotes.append(request)
        _ = Self.request(request, NIServiceMessages.acknowledge(notificationPort: ports.notification), timeout: 0.5)
        return request
    }

    private func serve(_ name: String) throws {
        var context = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        var shouldFree: DarwinBoolean = false
        let callback: CFMessagePortCallBack = { _, _, data, info in
            guard let info, let data else { return nil }
            let me = Unmanaged<NIService>.fromOpaque(info).takeUnretainedValue()
            me.received([UInt8](data as Data))
            return nil
        }
        guard let port = CFMessagePortCreateLocal(nil, name as CFString, callback, &context, &shouldFree) else {
            throw Failure.port(name)
        }
        CFMessagePortSetDispatchQueue(port, notifications)
        locals.append(port)
    }

    private func received(_ data: [UInt8]) {
        switch NIServiceMessages.notification(data) {
        case let .device(present, serial) where present:
            let first = lock.withLock {
                defer { if !serials.contains(serial) { serials.append(serial) } }
                return serials.isEmpty
            }
            if first { serialArrived.signal() }
        case let .control(has):
            onControl(has)
        default:
            break
        }
    }
}
