import Testing
@testable import RazerTune

@Test func comparesVersions() {
    #expect(Updater.isNewer("0.2.0", than: "0.1.0"))
    #expect(Updater.isNewer("0.10.0", than: "0.9.1"))
    #expect(Updater.isNewer("0.1.1", than: "0.1.0-3-gabc123"))
    #expect(!Updater.isNewer("0.1.0", than: "0.1.0"))
    #expect(!Updater.isNewer("0.1.0", than: "0.1.0-3-gabc123"))
}
