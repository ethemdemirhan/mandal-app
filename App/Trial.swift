#if DEBUG
import AppKit
import Capture
import Core
import FileSecurity
import Foundation

/// Debug builds only: `--trial` runs the normal app with its own empty archive, key and clipboard,
/// so it can be tried by hand without touching the user's data. It also shows up in the Dock.
@MainActor
enum Trial {
    static let argument = "--trial"
    static let pasteboard = NSPasteboard.Name("trial-clipboard")

    /// `--trial --samples` skips the welcome window and starts with made-up copies.
    static func addSamples(_ environment: AppEnvironment) async {
        guard CommandLine.arguments.contains(argument), CommandLine.arguments.contains("--samples"),
              let archive = environment.protection.archive else { return }
        environment.protection.change {
            $0.enabledKinds = Set(ItemKind.allCases)
            $0.hasSeenWelcome = true
        }
        do { try await Samples.add(to: archive) } catch { exit(1) }
        await environment.library.reload()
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
