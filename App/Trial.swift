#if DEBUG
import AppKit
import Capture
import Core
import FileSecurity
import Foundation
import Observability
import QuartzCore

/// Debug builds only: `--trial` runs the normal app with its own empty archive, key and clipboard,
/// so it can be tried by hand without touching the user's data. It also shows up in the Dock.
@MainActor
enum Trial {
    static let argument = "--trial"
    static let pasteboard = NSPasteboard.Name("trial-clipboard")

    /// `--trial --samples` skips the welcome window and starts with made-up copies. `--many` adds 10,000 texts for measurements.
    static func addSamples(_ environment: AppEnvironment) async {
        guard CommandLine.arguments.contains(argument), CommandLine.arguments.contains("--samples"),
              let archive = environment.protection.archive else { return }
        environment.protection.change {
            $0.enabledKinds = Set(ItemKind.allCases)
            $0.hasSeenWelcome = true
        }
        do {
            try await Samples.add(to: archive)
            if CommandLine.arguments.contains("--many") { try await Samples.addMany(to: archive) }
        } catch { exit(1) }
        await environment.library.reload()
    }

    /// `--measure` opens the shelves ten times and writes to standard error how long each took until the window was drawn.
    static func measure(_ shelves: ShelfController, _ environment: AppEnvironment) async {
        guard CommandLine.arguments.contains(argument), CommandLine.arguments.contains("--measure") else { return }
        var lines = "records: \(environment.library.records.count)\n"
        for _ in 0..<10 {
            let start = ContinuousClock.now
            shelves.toggle()
            for window in NSApp.windows where window.isVisible { window.displayIfNeeded() }
            CATransaction.flush()
            lines += "opened in \(milliseconds(since: start)) ms\n"
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            shelves.close()
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
        }
        do { try FileHandle.standardError.write(contentsOf: Data(lines.utf8)) } catch { exit(1) }
    }

    /// `--shelves` or `--log` opens that window at once, without the menu bar icon, which looks the same as the one of the real app.
    static func open(_ windows: [String: () -> Void]) {
        guard CommandLine.arguments.contains(argument) else { return }
        for (option, show) in windows where CommandLine.arguments.contains(option) { show() }
    }

    /// `--accessory --front` runs without a Dock icon, like the real app, and writes whether each window came to the front.
    /// The second time another app takes over right away, as after Touch ID.
    static func checkFront(_ windows: [(name: String, show: () -> Void)]) async {
        guard CommandLine.arguments.contains(argument), CommandLine.arguments.contains("--front") else { return }
        do {
            for (name, show) in windows {
                for isInterrupted in [false, true] {
                    let other = NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "com.apple.finder" }
                    other?.activate(from: .current)
                    NSApp.deactivate()
                    try await Task.sleep(for: .milliseconds(700))
                    let before = NSApp.isActive
                    show()
                    try await Task.sleep(for: .milliseconds(80))
                    if isInterrupted { other?.activate(from: .current) }
                    try await Task.sleep(for: .milliseconds(120))
                    let during = NSApp.isActive
                    try await Task.sleep(for: .milliseconds(900))
                    let line = "\(name) interrupted \(isInterrupted): before \(before), during \(during), after \(NSApp.isActive), key \(NSApp.keyWindow != nil)\n"
                    try FileHandle.standardError.write(contentsOf: Data(line.utf8))
                }
            }
        } catch { exit(1) }
    }

    static func places() -> AppEnvironment.Places {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Trial")
        let service = "\(Brand.identifier).trial"
        var places = AppEnvironment.Places()
        do {
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
            try MasterKey(store: KeychainStore(service: service, account: "master-key")).destroy()
        } catch { exit(1) }
        if let defaults = UserDefaults(suiteName: "trial") {
            defaults.removePersistentDomain(forName: "trial")
            places.defaults = defaults
        }
        places.logs = folder.appending(path: "Logs")
        places.archive = folder.appending(path: "Archive")
        places.keyService = service
        places.pasteboard = NSPasteboard(name: pasteboard)
        return places
    }
}
#endif
