import Foundation
import Testing
@testable import RazerTune

@Test func encodesRequests() {
    #expect(RazerBLE.request(0x21) == Data([0x21, 0x00, 0x00]))
    #expect(RazerBLE.request(RazerBLE.Command.presetEQ.set, [2]) == Data([0x93, 0x00, 0x01, 0x02]))
}

@Test func parsesFrames() {
    // GET reply and unsolicited notification
    #expect(RazerBLE.parse(Data([0x21, 0x01, 0x01, 0x52])) == .init(cmd: 0x21, ok: true, payload: [0x52]))
    #expect(RazerBLE.parse(Data([0x21, 0x02, 0x01, 0x50])) == .init(cmd: 0x21, ok: true, payload: [0x50], notify: true))
    // SET acknowledged / rejected
    #expect(RazerBLE.parse(Data([0x93, 0x01, 0x01, 0x00]))?.ok == true)
    #expect(RazerBLE.parse(Data([0x93, 0x01, 0x01, 0x03]))?.ok == false)
    // error status, truncated frames
    #expect(RazerBLE.parse(Data([0x21, 0x03, 0x00]))?.ok == false)
    #expect(RazerBLE.parse(Data([0x21, 0x01, 0x02, 0x50])) == nil)
    #expect(RazerBLE.parse(Data([0x21])) == nil)
}

/// Real 0x2D reply captured from a Barracuda X (fw 1.7.0.0).
@Test func parsesSourceList() throws {
    let hex = "2d01661a01a4f921800" + "4b348616e7a6c6168e2809973206950686f6e65001f007c3b2d89bb6c48616e7a6c6168e280997320" +
        "4d6163426f6f6b20416972000f00747446b7d1e1506978656c2036001a004cbb6f02b43d496e66696e697820534d41525420392048440" + "0"
    let bytes = stride(from: 0, to: hex.count, by: 2).map {
        UInt8(hex[hex.index(hex.startIndex, offsetBy: $0)...hex.index(hex.startIndex, offsetBy: $0 + 1)], radix: 16)!
    }
    let frame = try #require(RazerBLE.parse(Data(bytes)))
    let sources = RazerBLE.parseSources(frame.payload)
    #expect(sources.map(\.name) == ["Hanzlah’s iPhone", "Hanzlah’s MacBook Air", "Pixel 6", "Infinix SMART 9 HD"])
    #expect(sources.map(\.active) == [true, false, false, false])
    #expect(sources[0].address == [0xA4, 0xF9, 0x21, 0x80, 0x04, 0xB3])
}

@Test func readsEQ() {
    #expect(EQPreset(reading: 0) == .default)
    #expect(EQPreset(reading: 7) == .game)
    #expect(EQPreset(reading: 9) == .movie)
    #expect(EQPreset(reading: 2) == .music)
    #expect(EQPreset(reading: 0xFF) == .custom)
    #expect(EQPreset(reading: 5) == nil)
}
