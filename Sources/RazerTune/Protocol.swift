import CoreBluetooth

/// Razer audio BLE protocol ("Mabel" family: Barracuda X / Pro), reverse-engineered
/// from the official Razer Audio app (RzMobileAudioBLE.framework).
///
/// Request:  [cmd, 0x00, len, payload…]  -> write-without-response on `write`
/// Response: [cmd, status, len, payload…] <- notify on `notify`;
///           status 1 = reply to our request, 2 = unsolicited notification.
/// A SET command is its GET command | 0x80; its reply payload is [0x00] on success.
enum RazerBLE {
    nonisolated(unsafe) static let service = CBUUID(string: "FD65") // CBUUID is immutable
    nonisolated(unsafe) static let write = CBUUID(string: "416D0000-2D52-617A-6572-424C4501F40A")
    nonisolated(unsafe) static let notify = CBUUID(string: "416D0001-2D52-617A-6572-424C4501F40A")

    enum Command: UInt8 {
        case serial = 0x00
        case presetEQ = 0x13
        case gamingMode = 0x14
        case battery = 0x21
        case charging = 0x2A
        case quickSetting = 0x2B
        case autoPowerOff = 0x2C
        /// GET = paired source list, SET (0xAD) = switch the active source.
        case quickConnect = 0x2D

        var set: UInt8 { rawValue | 0x80 }
    }

    static func request(_ cmd: UInt8, _ payload: [UInt8] = []) -> Data {
        Data([cmd, 0x00, UInt8(payload.count)] + payload)
    }

    struct Frame: Equatable {
        let cmd: UInt8
        let ok: Bool
        let payload: [UInt8]
        /// Unsolicited (status 2): the headset changed on its own, not a reply to us.
        var notify = false
    }

    /// Returns nil for anything that is not a well-formed frame.
    static func parse(_ data: Data) -> Frame? {
        let b = [UInt8](data)
        guard b.count >= 3, b.count >= 3 + Int(b[2]) else { return nil }
        let payload = Array(b[3..<(3 + Int(b[2]))])
        let isSet = b[0] & 0x80 != 0
        // SET: device answers with result code 0 = OK. GET/notification: status 1 or 2.
        let ok = isSet ? (b[1] == 1 && payload.first == 0) : (b[1] == 1 || b[1] == 2)
        return Frame(cmd: b[0], ok: ok, payload: payload, notify: b[1] == 2)
    }
}

/// A phone/computer paired to the headset ("BT Quick Connect" in the Razer app).
struct SourceDevice: Hashable, Identifiable {
    let address: [UInt8]
    let name: String
    let active: Bool
    var id: [UInt8] { address }

    var symbol: String {
        let n = name.lowercased()
        if n.contains("ipad") || n.contains("tab") { return "ipad" }
        if n.contains("book") || n.contains("laptop") { return "laptopcomputer" }
        if n.contains("imac") || n.contains("mac") || n.contains("pc") || n.contains("desktop") { return "desktopcomputer" }
        if n.contains("tv") { return "tv" }
        return "iphone" // phones are the usual source, and their names vary most
    }
}

extension RazerBLE {
    /// Quick-connect list, one entry after another (verified on Barracuda X fw 1.7):
    /// [entryLen, state, addr×6, name…, 0x00], entryLen counting from `state`.
    /// state: 0 = paired only, 1 = connected, 3 = just switched to.
    static func parseSources(_ p: [UInt8]) -> [SourceDevice] {
        var out: [SourceDevice] = []
        var i = 0
        while i + 8 <= p.count {
            let end = i + 1 + Int(p[i])
            guard end <= p.count, end >= i + 8 else { break }
            let name = String(decoding: p[(i + 8)..<end].prefix { $0 != 0 }, as: UTF8.self)
            out.append(SourceDevice(address: Array(p[(i + 2)..<(i + 8)]), name: name, active: p[i + 1] != 0))
            i = end
        }
        return out
    }
}

/// Raw value is what SET (0x93) takes. GET (0x13) answers 0/7/8/9/0xFF instead.
enum EQPreset: UInt8, CaseIterable, Identifiable {
    case `default` = 0, game, music, movie
    case custom = 0xFF
    var id: UInt8 { rawValue }

    init?(reading v: UInt8) {
        self.init(rawValue: (7...9).contains(v) ? v - 6 : v)
    }

    var title: String {
        switch self {
        case .default: "Default"
        case .game: "Game"
        case .music: "Music"
        case .movie: "Movie"
        case .custom: "Custom"
        }
    }
}

/// Auto power-off choices the Razer app offers. Raw value = minutes, 0 = never.
enum AutoPowerOff: UInt8, CaseIterable, Identifiable {
    case never = 0, five = 5, fifteen = 15, thirty = 30, fortyFive = 45, sixty = 60
    var id: UInt8 { rawValue }
    var title: String { self == .never ? "Never" : "\(rawValue) min" }
}
