import AppKit
import SwiftUI
import Testing
@testable import RazerTune

/// Renders the menu with sample state. Set SNAPSHOT_DIR to also write PNGs for eyeballing.
@MainActor @Test(arguments: ["ready", "switching", "waiting", "searching", "update", "update-downloading", "update-ready"])
func menuRenders(state: String) throws {
    let h = HeadsetManager(bluetooth: false)
    let u = Updater(checks: false)
    h.currentName = "Barracuda X"
    switch state {
    case "ready", "switching":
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
        if state == "switching" { h.switchingTo = h.sources[1].id }
    case "waiting": h.phase = .waiting
    case "update", "update-downloading", "update-ready":
        if state == "update-downloading" { u.state = .downloading }
        if state == "update-ready" { u.state = .ready(URL(filePath: "/tmp")) }
        h.phase = .waiting
        u.available = Updater.Release(tag_name: "v0.1.10", assets: [])
    default: h.phase = .searching
    }

    let view = NSHostingView(rootView: MenuView().environment(h).environment(u).background(Color(white: 0.24))) // stands in for the panel blur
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

@MainActor @Test func switchHoldsListUntilConfirmed() {
    let h = HeadsetManager(bluetooth: false)
    let phone = SourceDevice(address: [1], name: "Phone", active: true)
    let mac = SourceDevice(address: [2], name: "Mac", active: false)
    h.sources = [phone, mac]
    h.switchingTo = mac.id
    h.updateSources([SourceDevice(address: [1], name: "Phone", active: false), mac]) // link dropping
    #expect(h.sources == [phone, mac])
    #expect(h.switchingTo == mac.id)
    let done = [SourceDevice(address: [1], name: "Phone", active: false), SourceDevice(address: [2], name: "Mac", active: true)]
    h.updateSources(done)
    #expect(h.sources == done.reversed()) // sorted by name, whatever order the headset sends
    #expect(h.switchingTo == nil)
}
