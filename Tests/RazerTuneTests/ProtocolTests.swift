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
    #expect(RazerBLE.parse(Data([0x21, 0x02, 0x01, 0x50]))?.ok == true)
    // SET acknowledged / rejected
    #expect(RazerBLE.parse(Data([0x93, 0x01, 0x01, 0x00]))?.ok == true)
    #expect(RazerBLE.parse(Data([0x93, 0x01, 0x01, 0x03]))?.ok == false)
    // error status, truncated frames
    #expect(RazerBLE.parse(Data([0x21, 0x03, 0x00]))?.ok == false)
    #expect(RazerBLE.parse(Data([0x21, 0x01, 0x02, 0x50])) == nil)
    #expect(RazerBLE.parse(Data([0x21])) == nil)
}
