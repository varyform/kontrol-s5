import Foundation
import IOKit
import IOUSBHost
import S5Kit

/// Something that can put a screen frame on the S5.
protocol ScreenTransport: AnyObject {
    /// Draws a frame (`ScreenFrame.encode`) on display 0 (left) or 1 (right).
    func draw(display: Int, frame: [UInt8]) throws
    func close()
}

extension NIService: ScreenTransport {}

/// The S5's screens straight over USB: interface 4, bulk endpoint 0x03. Works
/// only while nothing else (NI's hardware agent) has that interface open.
final class USBScreens: ScreenTransport {
    static let interfaceNumber = 4
    static let endpoint = 0x03

    enum Failure: Error, CustomStringConvertible {
        case notFound
        case busy(String)

        var description: String {
            switch self {
            case .notFound: "the S5's screen interface isn't there"
            case let .busy(why): "couldn't open the S5's screen interface (\(why))"
            }
        }
    }

    private let interface: IOUSBHostInterface
    private let pipe: IOUSBHostPipe

    init() throws {
        let matching = IOUSBHostInterface.__createMatchingDictionary(
            withVendorID: S5Layout.vendorID as NSNumber, productID: S5Layout.productID as NSNumber, bcdDevice: nil,
            interfaceNumber: Self.interfaceNumber as NSNumber, configurationValue: 1, interfaceClass: nil,
            interfaceSubclass: nil, interfaceProtocol: nil, speed: nil, productIDArray: nil)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching.takeRetainedValue())
        guard service != IO_OBJECT_NULL else { throw Failure.notFound }
        defer { IOObjectRelease(service) }
        do {
            interface = try IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil)
            pipe = try interface.copyPipe(withAddress: Self.endpoint)
        } catch {
            throw Failure.busy((error as NSError).localizedDescription)
        }
    }

    deinit { close() }

    func draw(display: Int, frame: [UInt8]) throws {
        let data = NSMutableData(bytes: frame, length: frame.count)
        var sent = 0
        try pipe.__sendIORequest(with: data, bytesTransferred: &sent, completionTimeout: 1.5)
    }

    func close() {
        interface.destroy()
    }
}
