import ServiceManagement
import SwiftUI

struct MenuView: View {
    @Environment(HeadsetManager.self) private var headset
    @Environment(Updater.self) private var updater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Headset header: plain, with a hairline under it instead of a card.
            VStack(spacing: 0) {
                status.padding(.top, -8) // panel edge margin only, no extra row padding
                Divider()
            }

            if headset.devices.count > 1 {
                Card {
                    Row("Headset") {
                        Picker("Headset", selection: Binding(
                            get: { headset.current?.identifier },
                            set: { id in if let p = headset.devices.first(where: { $0.identifier == id }) { headset.connect(p) } }
                        )) {
                            ForEach(headset.devices, id: \.identifier) { Text(headset.name(of: $0)).tag(Optional($0.identifier)) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
            }

            if headset.phase == .ready {
                if !headset.sources.isEmpty {
                    Text("Devices").font(.headline).padding(.horizontal, 10).padding(.top, 2)
                    Card {
                        ForEach(headset.sources) { source in
                            if source.id != headset.sources.first?.id { Divider() }
                            Row {
                                Label {
                                    Text(source.name).lineLimit(1).help(source.name)
                                } icon: {
                                    Image(systemName: source.symbol).frame(width: 20) // align names despite icon widths
                                }
                            } trailing: {
                                Button(headset.switchingTo == source.id ? "Connecting…" : source.active ? "Connected" : "Connect") {
                                    headset.switchSource(to: source)
                                }
                                .disabled(source.active || headset.switchingTo != nil)
                            }
                        }
                    }
                }

                Card {
                    if let eq = headset.eq {
                        Row("Equalizer") {
                            Picker("Equalizer", selection: Binding(get: { eq }, set: { headset.setEQ($0) })) {
                                ForEach(EQPreset.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                    if let on = headset.gamingMode {
                        Divider()
                        Row {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Gaming Mode")
                                Text("Lower audio latency").font(.subheadline).foregroundStyle(.secondary)
                            }
                        } trailing: {
                            Toggle("Gaming Mode", isOn: Binding(get: { on }, set: { headset.setGamingMode($0) }))
                                .labelsHidden()
                                .toggleStyle(.switch) .controlSize(.mini)
                        }
                    }
                    if let autoOff = headset.autoOff {
                        Divider()
                        Row("Auto Power Off") {
                            Picker("Auto Power Off", selection: Binding(get: { autoOff }, set: { headset.setAutoOff($0) })) {
                                ForEach(AutoPowerOff.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            }

            Card {
                Row("Open at Login") {
                    Toggle("Open at Login", isOn: $launchAtLogin)
                        .labelsHidden()
                        .toggleStyle(.switch) .controlSize(.mini)
                        .onChange(of: launchAtLogin) { _, on in
                            do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
                            catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                        }
                }
                Divider()
                Row("RazerTune \(updater.current)") {
                    Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
                }
            }
            if let release = updater.available {
                // Update row: plain like the headset header, with a hairline above.
                VStack(spacing: 0) {
                    Divider()
                    Row {
                        HStack(spacing: 8) {
                            Image(systemName: updater.state == .idle || updater.state == .failed ? "arrow.down.circle" : "arrow.down.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("RazerTune \(release.version)").lineLimit(1).fixedSize()
                                Text(updateSubtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    } trailing: {
                        Group {
                            switch updater.state {
                            case .idle, .failed:
                                Button("Update") { Task { await updater.download() } }
                            case .downloading:
                                Button("Update") {}.disabled(true) // subtitle says "Downloading…"; keeps the button width steady
                            case .ready:
                                Button("Restart") { updater.restart() }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.bottom, -8) // panel edge margin only, no extra row padding
                }
            }
        }
        .padding(12)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true) // size the panel to the content so the bottom margin isn't clipped
        .onAppear {
            // No fade when the panel closes; it should vanish instantly like a menu.
            NSApp.windows.forEach { $0.animationBehavior = .none }
        }
    }

    @ViewBuilder private var status: some View {
        switch headset.phase {
        case .bluetoothOff:
            Row { header("Bluetooth Is Off", "Turn on Bluetooth to reach your headset.", symbol: "antenna.radiowaves.left.and.right.slash") }
        case .unauthorized:
            Row { header("Bluetooth Access Needed", "Allow RazerTune in System Settings › Privacy & Security › Bluetooth.", symbol: "lock") }
        case .searching:
            Row { header("Looking for Devices", "Turn on your Razer headset.", symbol: "headphones") } trailing: {
                ProgressView().controlSize(.small)
            }
        case .connecting, .waiting, .ready:
            Row {
                HStack(spacing: 8) {
                    Image(systemName: "headphones")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 26)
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
            } trailing: {
                if let level = headset.battery {
                    Label("\(level)%", systemImage: batterySymbol(level))
                        .labelStyle(.titleAndIcon)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else if headset.phase == .connecting {
                    ProgressView().controlSize(.small)
                }
            }
        }
    }

    private func header(_ title: String, _ detail: String, symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var updateSubtitle: String {
        switch updater.state {
        case .idle: "New version"
        case .downloading: "Downloading…"
        case .ready: "Ready to install"
        case .failed: "Download failed"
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

/// A rounded group of rows, like a grouped-form section with a subtler fill.
private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    /// Soft grey a step lighter than the panel in dark mode; the faint `.quinary` grey in light mode.
    private var fill: AnyShapeStyle {
        scheme == .dark ? AnyShapeStyle(.white.opacity(0.1)) : AnyShapeStyle(.quinary)
    }

    @ViewBuilder var body: some View {
        let rows = VStack(alignment: .leading, spacing: 0) { content }.padding(.horizontal, 10)
        if #available(macOS 26, *) {
            // Concentric with the panel: radius = panel radius − the 12pt margin.
            rows.background(fill, in: ConcentricRectangle(corners: .concentric(minimum: 8), isUniform: true))
        } else {
            rows.background(fill, in: .rect(cornerRadius: 10))
        }
    }

}

/// One card row: label on the leading edge, control on the trailing edge.
private struct Row<Label: View, Trailing: View>: View {
    @ViewBuilder var label: Label
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            label
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 24)
        .padding(.vertical, 8)
    }
}

extension Row where Trailing == EmptyView {
    init(@ViewBuilder label: () -> Label) { self.init(label: label, trailing: { EmptyView() }) }
}

extension Row where Label == Text {
    init(_ title: String, @ViewBuilder trailing: () -> Trailing) { self.init(label: { Text(title) }, trailing: trailing) }
}
