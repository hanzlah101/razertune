import SwiftUI

@main
struct RazerTuneApp: App {
    @State private var headset = HeadsetManager()
    @State private var updater = Updater()

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environment(headset)
                .environment(updater)
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: .menuIcon)
                if let battery = headset.battery { Text("\(battery)%") }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

extension NSImage {
    static let menuIcon: NSImage = {
        let image = Bundle.main.image(forResource: "MenuIcon")
            ?? NSImage(systemSymbolName: "headphones", accessibilityDescription: "Razer")!
        image.isTemplate = true
        return image
    }()
}
