import Foundation
import IOKit.hid
import S5Kit

/// The S5's HID interface: input reports in, LED reports out. Runs on the
/// main run loop; the S5 reconnects by itself when plugged back in.
@MainActor
final class HIDController {
    var onConnect: (Bool) -> Void = { _ in }
    var onReport: ([UInt8]) -> Void = { _ in }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)

    var isConnected: Bool { device != nil }

    func start() {
        let matching = [kIOHIDVendorIDKey: S5Layout.vendorID, kIOHIDProductIDKey: S5Layout.productID] as CFDictionary
        IOHIDManagerSetDeviceMatching(manager, matching)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            let me = Unmanaged<HIDController>.fromOpaque(ctx!).takeUnretainedValue()
            MainActor.assumeIsolated { me.attach(device) }
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            let me = Unmanaged<HIDController>.fromOpaque(ctx!).takeUnretainedValue()
            MainActor.assumeIsolated { me.detach(device) }
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func attach(_ d: IOHIDDevice) {
        guard device == nil else { return }
        // Take the S5 for ourselves so nothing else writes its LEDs; share it
        // if that's refused.
        if IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeSeizeDevice)) != kIOReturnSuccess {
            IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = d
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 512, { ctx, _, _, _, reportID, report, length in
            let me = Unmanaged<HIDController>.fromOpaque(ctx!).takeUnretainedValue()
            var bytes = Array(UnsafeBufferPointer(start: report, count: length))
            // Make sure the report starts with its ID, as the layout counts it.
            let lengths = [S5Layout.controlsReportLength, S5Layout.analogReportLength]
            if !lengths.contains(bytes.count), lengths.contains(bytes.count + 1) {
                bytes.insert(UInt8(reportID), at: 0)
            }
            MainActor.assumeIsolated { me.onReport(bytes) }
        }, me)
        onConnect(true)
        // The S5 only reports changes: read where everything is now.
        for (id, length) in [(S5Layout.controlsReportID, S5Layout.controlsReportLength),
                             (S5Layout.analogReportID, S5Layout.analogReportLength)] {
            var report = [UInt8](repeating: 0, count: length)
            report[0] = id
            var size = CFIndex(length)
            let status = report.withUnsafeMutableBufferPointer {
                IOHIDDeviceGetReport(d, kIOHIDReportTypeInput, CFIndex(id), $0.baseAddress!, &size)
            }
            if status == kIOReturnSuccess {
                if size == length - 1 { report = [id] + report.prefix(size) }
                onReport(Array(report.prefix(length)))
            }
        }
    }

    private func detach(_ d: IOHIDDevice) {
        guard d == device else { return }
        device = nil
        onConnect(false)
    }

    /// `bytes` excludes the report ID.
    @discardableResult
    func send(report id: UInt8, _ bytes: [UInt8]) -> Bool {
        guard let device else { return false }
        let data = [id] + bytes
        return data.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(id), $0.baseAddress!, data.count)
        } == kIOReturnSuccess
    }
}
