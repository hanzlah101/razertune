import CoreBluetooth
import Observation

/// Finds Razer audio devices over BLE, keeps one connected, and mirrors its settings.
@MainActor @Observable
final class HeadsetManager: NSObject {
    enum Phase: Equatable { case bluetoothOff, unauthorized, searching, connecting, waiting, ready }

    var phase: Phase = .searching
    var devices: [CBPeripheral] = []
    var current: CBPeripheral?
    var currentName: String?

    var battery: Int?
    var charging = false
    var eq: EQPreset?
    var gamingMode: Bool?
    var autoOff: AutoPowerOff?
    /// Phones/computers paired to the headset that it can switch its Bluetooth link to.
    var sources: [SourceDevice] = []
    /// Device a switch was requested to; set until the headset reports it active (or gives up).
    var switchingTo: SourceDevice.ID?
    @ObservationIgnored private var switchTimeout: Task<Void, Never>?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var writeChar: CBCharacteristic?
    @ObservationIgnored private var pending: (id: Int, cmd: UInt8, cont: CheckedContinuation<RazerBLE.Frame?, Never>)?
    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var tail: Task<Void, Never>?
    @ObservationIgnored private var poller: Task<Void, Never>?
    @ObservationIgnored private var waiter: Task<Void, Never>?
    @ObservationIgnored private var names: [String: String] = UserDefaults.standard.dictionary(forKey: "names") as? [String: String] ?? [:]
    @ObservationIgnored private var savedID: UUID? {
        get { UserDefaults.standard.string(forKey: "device").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "device") }
    }

    /// `bluetooth: false` builds an inert instance for UI snapshots.
    init(bluetooth: Bool = true) {
        super.init()
        if bluetooth { central = CBCentralManager(delegate: self, queue: .main) }
    }

    func name(of p: CBPeripheral) -> String {
        names[p.identifier.uuidString] ?? p.name ?? "Razer Device"
    }

    // MARK: Connection

    func connect(_ p: CBPeripheral) {
        if let old = current, old != p { central?.cancelPeripheralConnection(old) }
        savedID = p.identifier
        current = p
        currentName = name(of: p)
        p.delegate = self
        startConnecting(p)
    }

    /// `connect` never times out, so it also reconnects whenever the headset powers back on.
    /// After a few seconds without a link, say so instead of spinning on "Connecting…".
    private func startConnecting(_ p: CBPeripheral) {
        phase = .connecting
        central?.connect(p)
        waiter?.cancel()
        waiter = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled, phase == .connecting { phase = .waiting }
        }
    }

    private func adopt(_ p: CBPeripheral) {
        guard !devices.contains(p) else { return }
        devices.append(p)
        // Auto-connect the remembered device, or the only one we see.
        if current == nil && (savedID == nil || savedID == p.identifier || devices.count == 1) { connect(p) }
    }

    private func resetState() {
        battery = nil; charging = false; eq = nil; gamingMode = nil; autoOff = nil; sources = []
        switchTimeout?.cancel()
        switchingTo = nil
        writeChar = nil
        poller?.cancel()
        if let pending { self.pending = nil; pending.cont.resume(returning: nil) }
    }

    // MARK: Commands

    func setEQ(_ value: EQPreset) {
        let old = eq
        eq = value
        Task { if await send(.presetEQ, [value.rawValue]) == false { eq = old } }
    }

    func setGamingMode(_ on: Bool) {
        let old = gamingMode
        gamingMode = on
        Task { if await send(.gamingMode, [on ? 1 : 0]) == false { gamingMode = old } }
    }

    func setAutoOff(_ value: AutoPowerOff) {
        let old = autoOff
        autoOff = value
        Task { if await send(.autoPowerOff, [value.rawValue]) == false { autoOff = old } }
    }

    func switchSource(to device: SourceDevice) {
        guard !device.active, switchingTo == nil else { return }
        switchingTo = device.id
        // Links drop and come back for a few seconds; `updateSources` holds the list still meanwhile.
        switchTimeout = Task {
            let accepted = await send(.quickConnect, device.address)
            if accepted { try? await Task.sleep(for: .seconds(10)) }
            guard !Task.isCancelled else { return }
            switchingTo = nil
            _ = await request(RazerBLE.Command.quickConnect.rawValue)
        }
    }

    /// Applies a fresh source list, except mid-switch, where only the confirmed end state is shown.
    func updateSources(_ list: [SourceDevice]) {
        if let target = switchingTo {
            guard list.contains(where: { $0.id == target && $0.active }) else { return }
            switchingTo = nil
            switchTimeout?.cancel()
        }
        // The headset reorders by recency; sort by name so rows never jump around.
        sources = list.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.address.lexicographicallyPrecedes($1.address) : order == .orderedAscending
        }
    }

    private func send(_ cmd: RazerBLE.Command, _ payload: [UInt8]) async -> Bool {
        await request(cmd.set, payload)?.ok ?? false
    }

    private func refresh() async {
        for cmd: RazerBLE.Command in [.battery, .charging, .quickConnect, .presetEQ, .gamingMode, .autoPowerOff] {
            _ = await request(cmd.rawValue)
        }
    }

    /// Requests run strictly one at a time; each waits for the reply carrying its command byte.
    private func request(_ cmd: UInt8, _ payload: [UInt8] = []) async -> RazerBLE.Frame? {
        let previous = tail
        let task = Task { () -> RazerBLE.Frame? in
            await previous?.value
            return await self.transmit(cmd, payload)
        }
        tail = Task { _ = await task.value }
        return await task.value
    }

    private func transmit(_ cmd: UInt8, _ payload: [UInt8]) async -> RazerBLE.Frame? {
        guard let p = current, let w = writeChar else { return nil }
        nextID += 1
        let id = nextID
        return await withCheckedContinuation { cont in
            pending = (id, cmd, cont)
            p.writeValue(RazerBLE.request(cmd, payload), for: w, type: .withoutResponse)
            Task {
                try? await Task.sleep(for: .seconds(2))
                if let pending, pending.id == id { self.pending = nil; pending.cont.resume(returning: nil) }
            }
        }
    }

    private func apply(_ f: RazerBLE.Frame) {
        guard f.ok, let v = f.payload.first, let cmd = RazerBLE.Command(rawValue: f.cmd) else { return }
        switch cmd {
        case .battery: battery = Int(v)
        case .charging: charging = v != 0
        case .presetEQ: eq = EQPreset(reading: v)
        case .gamingMode: gamingMode = v != 0
        case .quickSetting: gamingMode = v == 1
        case .autoPowerOff: autoOff = AutoPowerOff(rawValue: v)
        case .quickConnect:
            // A notification carries only the entry that changed; fetch the whole list again.
            if f.notify { Task { _ = await request(cmd.rawValue) } } else { updateSources(RazerBLE.parseSources(f.payload)) }
        case .serial: break
        }
    }
}

extension HeadsetManager: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            phase = .searching
            if let current { startConnecting(current) }
            let known = c.retrieveConnectedPeripherals(withServices: [RazerBLE.service])
                + c.retrievePeripherals(withIdentifiers: savedID.map { [$0] } ?? [])
            known.forEach(adopt)
            c.scanForPeripherals(withServices: [RazerBLE.service])
        case .unauthorized: phase = .unauthorized
        default:
            phase = .bluetoothOff
            resetState()
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        if let name = Self.modelName(ad), names[p.identifier.uuidString] != name {
            names[p.identifier.uuidString] = name
            UserDefaults.standard.set(names, forKey: "names")
            if p == current { currentName = name }
        }
        adopt(p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard p == current else { return c.cancelPeripheralConnection(p) }
        waiter?.cancel()
        phase = .connecting
        p.discoverServices([RazerBLE.service])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if p == current { c.connect(p) }
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard p == current else { return }
        resetState()
        startConnecting(p)
    }

    /// Razer manufacturer data: company 0x068E, then product id (little endian).
    static func modelName(_ ad: [String: Any]) -> String? {
        guard let d = ad[CBAdvertisementDataManufacturerDataKey] as? Data, d.count >= 4,
              d[d.startIndex] == 0x8E, d[d.startIndex + 1] == 0x06 else { return nil }
        let pid = UInt16(d[d.startIndex + 2]) | UInt16(d[d.startIndex + 3]) << 8
        return [0x0551: "Barracuda X"][pid]
    }
}

extension HeadsetManager: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = p.services?.first(where: { $0.uuid == RazerBLE.service }) else { return }
        p.discoverCharacteristics([RazerBLE.write, RazerBLE.notify], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            if ch.uuid == RazerBLE.write { writeChar = ch }
            if ch.uuid == RazerBLE.notify { p.setNotifyValue(true, for: ch) }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard ch.isNotifying, writeChar != nil else { return }
        phase = .ready
        poller?.cancel()
        poller = Task {
            await refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(120))
                if !Task.isCancelled { _ = await request(RazerBLE.Command.battery.rawValue) }
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let data = ch.value, let frame = RazerBLE.parse(data) else { return }
        apply(frame)
        if !frame.notify, let pending, pending.cmd == frame.cmd {
            self.pending = nil
            pending.cont.resume(returning: frame)
        }
    }
}
