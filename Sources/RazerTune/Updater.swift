import AppKit
import Observation

/// Checks GitHub Releases for a newer build and swaps the installed app in place.
@MainActor @Observable
final class Updater {
    struct Release: Decodable {
        let tag_name: String
        let assets: [Asset]
        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        var version: String { String(tag_name.trimmingPrefix("v")) }
    }

    static let latestURL = URL(string: "https://api.github.com/repos/hanzlah101/razertune/releases/latest")!
    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    var available: Release?
    var installing = false
    var failed = false

    /// `checks: false` builds an inert instance for UI snapshots.
    init(checks: Bool = true) {
        guard checks else { return }
        Task {
            while true {
                await check()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    nonisolated static func isNewer(_ latest: String, than current: String) -> Bool {
        latest.compare(current, options: .numeric) == .orderedDescending
    }

    func check() async {
        guard let (data, _) = try? await URLSession.shared.data(from: Self.latestURL),
              let release = try? JSONDecoder().decode(Release.self, from: data),
              Self.isNewer(release.version, than: current) else { return }
        available = release
    }

    /// Downloads the release zip, verifies its signature, replaces this app bundle, and relaunches.
    func install() async {
        guard let asset = available?.assets.first(where: { $0.name.hasSuffix(".zip") }) else { return }
        installing = true
        failed = false
        do {
            let (zip, _) = try await URLSession.shared.download(from: asset.browser_download_url)
            let app = Bundle.main.bundleURL
            try await Task.detached { try Self.replace(app, withAppIn: zip) }.value
            try Self.run("/bin/sh", "-c", "sleep 1; /usr/bin/open \"$0\"", app.path)
            NSApp.terminate(nil)
        } catch {
            installing = false
            failed = true
        }
    }

    nonisolated static func replace(_ app: URL, withAppIn zip: URL) throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try run("/usr/bin/ditto", "-x", "-k", zip.path, dir.path, wait: true)
        let new = dir.appending(path: "RazerTune.app")
        try run("/usr/bin/codesign", "--verify", "--deep", "--strict", new.path, wait: true)
        _ = try FileManager.default.replaceItemAt(app, withItemAt: new)
    }

    nonisolated static func run(_ tool: String, _ args: String..., wait: Bool = false) throws {
        let p = Process()
        p.executableURL = URL(filePath: tool)
        p.arguments = args
        try p.run()
        guard wait else { return }
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw CocoaError(.fileWriteUnknown) }
    }
}
