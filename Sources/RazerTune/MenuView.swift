import ServiceManagement
import SwiftUI

struct MenuView: View {
    @Environment(HeadsetManager.self) private var headset
    @Environment(Updater.self) private var updater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            if let release = updater.available {
                Section {
                    LabeledContent {
                        switch updater.state {
                        case .idle, .failed:
                            Button("Update") { Task { await updater.download() } }
                        case .downloading:
                            Button("Downloading…") {}.disabled(true)
                        case .ready:
                            Button("Restart") { updater.restart() }.buttonStyle(.borderedProminent)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: updater.state == .idle || updater.state == .failed ? "arrow.down.circle" : "arrow.down.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("RazerTune \(release.version)")
                                Text(updateSubtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section { status }

            if headset.devices.count > 1 {
                Section {
                    Picker("Headset", selection: Binding(
                        get: { headset.current?.identifier },
                        set: { id in if let p = headset.devices.first(where: { $0.identifier == id }) { headset.connect(p) } }
                    )) {
                        ForEach(headset.devices, id: \.identifier) { Text(headset.name(of: $0)).tag(Optional($0.identifier)) }
                    }
                }
            }

            if headset.phase == .ready {
                if !headset.sources.isEmpty {
                    Section {
                        ForEach(headset.sources) { source in
                            LabeledContent {
                                Button(headset.switchingTo == source.id ? "Connecting…" : source.active ? "Connected" : "Connect") {
                                    headset.switchSource(to: source)
                                }
                                .disabled(source.active || headset.switchingTo != nil)
                            } label: {
                                Label {
                                    Text(source.name).lineLimit(1).help(source.name)
                                } icon: {
                                    Image(systemName: source.symbol).frame(width: 20) // align names despite icon widths
                                }
                            }
                        }
                    } header: {
                        Text("Devices").padding(.top, -16) // macOS has no compact section spacing
                    }
                }

                Section {
                    if let eq = headset.eq {
                        Picker("Equalizer", selection: Binding(get: { eq }, set: { headset.setEQ($0) })) {
                            ForEach(EQPreset.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    if let on = headset.gamingMode {
                        Toggle(isOn: Binding(get: { on }, set: { headset.setGamingMode($0) })) {
                            Text("Gaming Mode")
                            Text("Lower audio latency")
                        }
                    }
                    if let autoOff = headset.autoOff {
                        Picker("Auto Power Off", selection: Binding(get: { autoOff }, set: { headset.setAutoOff($0) })) {
                            ForEach(AutoPowerOff.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
            }

            Section {
                Toggle("Open at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
                LabeledContent {
                    Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Text("RazerTune \(updater.current)")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden) // let the menu panel's blur show through
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.5)) // tint the blur so text reads
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        // Grouped forms inset ~20pt (more at the top); trim to an even 8pt panel margin.
        .padding(.horizontal, -12)
        .padding(.top, -12)
        .padding(.bottom, -12)
        .frame(width: 320)
    }

    @ViewBuilder private var status: some View {
        switch headset.phase {
        case .bluetoothOff:
            LabeledContent {} label: {
                Label("Bluetooth Is Off", systemImage: "antenna.radiowaves.left.and.right.slash")
                Text("Turn on Bluetooth to reach your headset.")
            }
        case .unauthorized:
            LabeledContent {} label: {
                Label("Bluetooth Access Needed", systemImage: "lock")
                Text("Allow RazerTune in System Settings › Privacy & Security › Bluetooth.")
            }
        case .searching:
            LabeledContent { ProgressView().controlSize(.small) } label: {
                Label("Looking for Devices", systemImage: "headphones")
                Text("Turn on your Razer headset.")
            }
        case .connecting, .waiting, .ready:
            LabeledContent {
                if let level = headset.battery {
                    Label("\(level)%", systemImage: batterySymbol(level))
                        .labelStyle(.titleAndIcon)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else if headset.phase == .connecting {
                    ProgressView().controlSize(.small)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "headphones")
                        .font(.title2)
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headset.currentName ?? "Razer Headset").font(.headline)
                        HStack(spacing: 4) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 7))
                                .foregroundStyle(headset.phase == .ready ? .green : headset.phase == .waiting ? .gray : .orange)
                            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var updateSubtitle: String {
        switch updater.state {
        case .idle: "New version available"
        case .downloading: "Downloading…"
        case .ready: "Restart to finish updating"
        case .failed: "Update failed. Try again."
        }
    }

    private var subtitle: String {
        switch headset.phase {
        case .ready: headset.charging ? "Connected · Charging" : "Connected"
        case .waiting: "Not connected · turn the headset on"
        default: "Connecting…"
        }
    }

    private func batterySymbol(_ level: Int) -> String {
        if headset.charging { return "battery.100percent.bolt" }
        return switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
