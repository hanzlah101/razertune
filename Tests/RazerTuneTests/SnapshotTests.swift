import AppKit
import SwiftUI
import Testing
@testable import RazerTune

/// Renders the menu with sample state. Set SNAPSHOT_DIR to also write PNGs for eyeballing.
@MainActor @Test(arguments: ["ready", "waiting", "searching", "update"])
func menuRenders(state: String) throws {
    let h = HeadsetManager(bluetooth: false)
    let u = Updater(checks: false)
    h.currentName = "Barracuda X"
    switch state {
    case "ready":
        h.phase = .ready
        h.battery = 82
        h.eq = .game
        h.gamingMode = true
        h.autoOff = .fifteen
        h.sources = [
            SourceDevice(address: [1, 2, 3, 4, 5, 6], name: "Hanzlah’s iPhone", active: true),
            SourceDevice(address: [6, 5, 4, 3, 2, 1], name: "Hanzlah’s MacBook Air", active: false),
            SourceDevice(address: [6, 5, 4, 3, 2, 2], name: "Pixel 6", active: false),
        ]
    case "waiting": h.phase = .waiting
    case "update":
        h.phase = .waiting
        u.available = Updater.Release(tag_name: "v9.0.0", assets: [])
    default: h.phase = .searching
    }

    let view = NSHostingView(rootView: MenuView().environment(h).environment(u))
    let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    let size = view.fittingSize
    #expect(size.width == 320)
    #expect(size.height > 80 && size.height < 900)

    guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
    window.setContentSize(size)
    view.layoutSubtreeIfNeeded()
    let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/menu-\(state).png"))
}
