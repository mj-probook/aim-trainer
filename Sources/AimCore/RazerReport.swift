import Foundation

/// The bytes of the Razer USB command that reads or writes a mouse's DPI.
/// Layout from the openrazer Linux driver (razercommon.h, razerchromacommon.c):
/// status, transaction id, 3 unused, data size, command class, command id,
/// 80 argument bytes, checksum (XOR of bytes 2..<88), 1 unused. 90 bytes.
public enum RazerReport {
    public static let length = 90

    public enum ReplyError: LocalizedError, Equatable {
        case wrongLength(Int)
        case notSuccess(status: UInt8)
        case notADpiReply

        public var errorDescription: String? {
            switch self {
            case .wrongLength(let length): "The mouse sent \(length) bytes instead of \(RazerReport.length)."
            case .notSuccess(status: statusNoAnswer):
                "The mouse did not answer. A wireless mouse sleeps when idle: move it and try again."
            case .notSuccess(let status): "The mouse rejected the command (status \(status))."
            case .notADpiReply: "The mouse answered a different command."
            }
        }
    }

    /// The mouse has the command but no answer yet; read the reply again.
    static let statusBusy: UInt8 = 0x01

    public static func isBusy(_ reply: [UInt8]) -> Bool { reply.first == statusBusy }

    /// The dongle got no answer from the mouse.
    static let statusNoAnswer: UInt8 = 0x04

    static let transactionID: UInt8 = 0x1f  // the id the DeathAdder V4 Pro expects
    static let miscClass: UInt8 = 0x04
    static let getDPI: UInt8 = 0x85
    static let setDPI: UInt8 = 0x05
    static let statusSuccess: UInt8 = 0x02
    public static let dpiRange = 100...50_000

    public static func readDPI() -> [UInt8] {
        build(command: getDPI, arguments: [0x00])
    }

    /// Writes with storage flag 0x01, as openrazer does.
    public static func writeDPI(x: Int, y: Int) -> [UInt8] {
        let x = min(max(x, dpiRange.lowerBound), dpiRange.upperBound)
        let y = min(max(y, dpiRange.lowerBound), dpiRange.upperBound)
        return build(command: setDPI, arguments: [
            0x01, UInt8(x >> 8), UInt8(x & 0xff), UInt8(y >> 8), UInt8(y & 0xff),
        ])
    }

    public static func parseDPI(_ reply: [UInt8]) throws -> (x: Int, y: Int) {
        guard reply.count == length else { throw ReplyError.wrongLength(reply.count) }
        guard reply[0] == statusSuccess else { throw ReplyError.notSuccess(status: reply[0]) }
        guard reply[6] == miscClass, reply[7] == getDPI else { throw ReplyError.notADpiReply }
        return (Int(reply[9]) << 8 | Int(reply[10]), Int(reply[11]) << 8 | Int(reply[12]))
    }

    private static func build(command: UInt8, arguments: [UInt8]) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: length)
        r[1] = transactionID
        r[5] = 0x07  // data size of both DPI commands
        r[6] = miscClass
        r[7] = command
        r.replaceSubrange(8..<8 + arguments.count, with: arguments)
        r[88] = r[2..<88].reduce(0, ^)
        return r
    }
}
