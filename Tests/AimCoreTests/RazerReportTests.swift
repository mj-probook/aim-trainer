import Testing
@testable import AimCore

/// Reply captured from MJ's DeathAdder V4 Pro on 2026-12-11 (3200 DPI).
private func capturedReply() -> [UInt8] {
    var r = [UInt8](repeating: 0, count: 90)
    let head: [UInt8] = [0x02, 0x1f, 0, 0, 0, 0x07, 0x04, 0x85, 0x00, 0x0c, 0x80, 0x0c, 0x80]
    r.replaceSubrange(0..<head.count, with: head)
    return r
}

@Test func readRequestMatchesTheBytesTheMouseAnswered() {
    let r = RazerReport.readDPI()
    #expect(r.count == 90)
    #expect(Array(r[0..<9]) == [0x00, 0x1f, 0, 0, 0, 0x07, 0x04, 0x85, 0x00])
    #expect(r[88] == 0x07 ^ 0x04 ^ 0x85)
    #expect(r[89] == 0)
}

@Test func parsesTheCapturedReply() throws {
    let dpi = try RazerReport.parseDPI(capturedReply())
    #expect(dpi.x == 3200 && dpi.y == 3200)
}

@Test func writeRequestCarriesDpiHighByteFirst() {
    let r = RazerReport.writeDPI(x: 800, y: 800)
    #expect(Array(r[5..<13]) == [0x07, 0x04, 0x05, 0x01, 0x03, 0x20, 0x03, 0x20])
    #expect(r[88] == r[2..<88].reduce(0, ^))
}

@Test func writeClampsToTheRangeTheMouseAccepts() throws {
    #expect(Array(RazerReport.writeDPI(x: 5, y: 999_999)[9..<13]) == [0x00, 0x64, 0xc3, 0x50])
}

@Test func rejectsShortReply() {
    #expect(throws: RazerReport.ReplyError.self) { try RazerReport.parseDPI([0x02, 0x1f]) }
}

@Test func rejectsReplyThatIsNotSuccess() {
    var r = capturedReply(); r[0] = 0x03  // 0x03 = command failed
    #expect(throws: RazerReport.ReplyError.self) { try RazerReport.parseDPI(r) }
}

@Test func rejectsReplyToADifferentCommand() {
    var r = capturedReply(); r[7] = 0x05
    #expect(throws: RazerReport.ReplyError.self) { try RazerReport.parseDPI(r) }
}

@Test func aMouseThatDoesNotAnswerIsReportedAsAsleep() {
    // Status 0x04: the dongle got no answer from the mouse. Seen on 2026-12-11 after the mouse sat idle.
    var r = capturedReply(); r[0] = 0x04
    do {
        _ = try RazerReport.parseDPI(r)
        Issue.record("expected an error")
    } catch {
        #expect(error.localizedDescription == "The mouse did not answer. A wireless mouse sleeps when idle: move it and try again.")
    }
}

@Test func otherFailuresNameTheStatus() {
    #expect(RazerReport.ReplyError.notSuccess(status: 0x03).localizedDescription == "The mouse rejected the command (status 3).")
}

@Test func aBusyReplyIsRecognizedSoTheCallerCanReadAgain() {
    var r = capturedReply()
    #expect(!RazerReport.isBusy(r))
    r[0] = 0x01
    #expect(RazerReport.isBusy(r))
    #expect(!RazerReport.isBusy([]))
}
