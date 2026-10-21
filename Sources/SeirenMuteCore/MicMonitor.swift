import Foundation
import IOKit.hid

/// Watches the Seiren's HID interface and reports mute-button state changes.
/// Reading this device needs no TCC permission (it is a consumer-control
/// device, not a keyboard), so it works from any context.
public final class MicMonitor {
    public var onMuteChange: ((Bool) -> Void)?
    public var onConnectionChange: ((Bool) -> Void)?
    /// Every raw input report, for diagnostics.
    public var onRawReport: ((UInt32, [UInt8]) -> Void)?

    private let manager: IOHIDManager

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: SeirenDevice.vendorID,
            kIOHIDProductIDKey: SeirenDevice.productID,
        ] as CFDictionary)
    }

    /// Schedules on the current run loop. Returns the IOHIDManagerOpen result.
    @discardableResult
    public func start() -> IOReturn {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputReportCallback(manager, { ctx, _, _, _, reportID, report, length in
            let monitor = Unmanaged<MicMonitor>.fromOpaque(ctx!).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            monitor.onRawReport?(reportID, bytes)
            if let muted = MicReport.muteState(reportID: reportID, bytes: bytes) {
                monitor.onMuteChange?(muted)
            }
        }, ctx)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, _ in
            Unmanaged<MicMonitor>.fromOpaque(ctx!).takeUnretainedValue().onConnectionChange?(true)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, _ in
            Unmanaged<MicMonitor>.fromOpaque(ctx!).takeUnretainedValue().onConnectionChange?(false)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        return IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }
}
