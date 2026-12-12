import AimCore
import Foundation
import IOKit.hid

/// Sends DPI commands to a Razer mouse as HID feature reports. Bytes come from `RazerReport`.
final class RazerMouse {
    enum MouseError: LocalizedError {
        case io(String, IOReturn)
        case notConfirmed(asked: Int, mouseSays: Int)

        var errorDescription: String? {
            switch self {
            case .io(let step, let code): "The mouse refused the \(step) (code \(String(UInt32(bitPattern: code), radix: 16)))."
            case .notConfirmed(let asked, let says): "Asked for \(asked) DPI but the mouse reports \(says)."
            }
        }
    }

    static let razerVendorID = 0x1532
    /// The mouse needs this long between taking a command and having the reply ready.
    static let replyWaitMicroseconds: UInt32 = 60_000

    let name: String
    private let device: IOHIDDevice

    private init(device: IOHIDDevice, name: String) {
        self.device = device
        self.name = name
    }

    /// A Razer mouse exposes several HID devices. Only the one with mouse usage and a
    /// 90-byte feature report takes commands.
    static func find() -> RazerMouse? {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: razerVendorID] as CFDictionary)
        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        func int(_ d: IOHIDDevice, _ key: String) -> Int? { IOHIDDeviceGetProperty(d, key as CFString) as? Int }
        guard let device = devices.first(where: {
            int($0, kIOHIDPrimaryUsagePageKey) == kHIDPage_GenericDesktop
                && int($0, kIOHIDPrimaryUsageKey) == kHIDUsage_GD_Mouse
                && int($0, kIOHIDMaxFeatureReportSizeKey) == RazerReport.length
        }) else { return nil }
        let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Razer mouse"
        return RazerMouse(device: device, name: name)
    }

    func readDPI() throws -> Int {
        try parseDPI(exchange(RazerReport.readDPI()))
    }

    /// Writes, then reads back. Throws unless the mouse then reports the value asked for.
    func setDPI(_ dpi: Int) throws {
        _ = try exchange(RazerReport.writeDPI(x: dpi, y: dpi))
        let now = try readDPI()
        if now != dpi { throw MouseError.notConfirmed(asked: dpi, mouseSays: now) }
    }

    private func parseDPI(_ reply: [UInt8]) throws -> Int { try RazerReport.parseDPI(reply).x }

    private func exchange(_ request: [UInt8]) throws -> [UInt8] {
        var result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else { throw MouseError.io("open", result) }
        defer { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }

        result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, request, request.count)
        guard result == kIOReturnSuccess else { throw MouseError.io("command", result) }
        usleep(Self.replyWaitMicroseconds)

        var reply = [UInt8](repeating: 0, count: RazerReport.length)
        var length = reply.count
        // Status 0x01 means the mouse is still working on it; a wireless dongle can take longer than one wait.
        for _ in 0..<3 {
            length = reply.count
            result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &reply, &length)
            guard result == kIOReturnSuccess else { throw MouseError.io("reply", result) }
            guard reply[0] == 0x01 else { break }
            usleep(Self.replyWaitMicroseconds)
        }
        return Array(reply.prefix(length))
    }
}
