#if DEBUG
import AppKit
import Core
import FileSecurity
import Localization
import Observability
import Shelves
import SwiftUI

/// Debug builds only: `--picture <welcome|general|capture|privacy|log|shelves> <en|tr> [light]` writes a PNG of the window's content to standard output,
/// so its look can be reviewed without the screen. Uses made-up events and separate settings.
enum WindowPicture {
    static let argument = "--picture"

    @MainActor
    static func write(_ options: [String]) async -> Int32 {
        let name = "picture-\(UUID().uuidString)"
        let folder = FileManager.default.temporaryDirectory.appending(path: name)
        guard options.count >= 2, let language = AppLanguage(rawValue: options[1]),
              let defaults = UserDefaults(suiteName: name) else { return 2 }
        defer { defaults.removePersistentDomain(forName: name) }
        do {
            // Its own key, deleted at once, and its own clipboard.
            let key = "\(Brand.identifier).\(name)"
            let places = AppEnvironment.Places(
                defaults: defaults, logs: folder.appending(path: "Logs"), archive: folder.appending(path: "Archive"), keyService: key,
                pasteboard: NSPasteboard(name: .init(name)))
            let environment = AppEnvironment(places)
            environment.language.selection = language
            let content: NSView
            switch options[0] {
            case "welcome", "general", "capture", "privacy":
                await environment.protection.load()
                try MasterKey(store: KeychainStore(service: key, account: "master-key")).destroy()
                environment.protection.change { $0.customRules = ["PROJECT-[0-9]+"] }
                if options[0] == "welcome" {
                    content = NSHostingView(rootView: WelcomeView(
                        language: environment.language, protection: environment.protection, preferences: environment.preferences) {}.background(.windowBackground))
                } else {
                    content = NSHostingView(rootView: SettingsView(
                        language: environment.language, preferences: environment.preferences, protection: environment.protection, lock: environment.lock, loginStart: environment.loginStart,
                        page: SettingsView.Page(rawValue: options[0]) ?? .general).background(.windowBackground))
                }
            case "log":
                TraceContext.$current.withValue(.root()) {
                    environment.log.emit(.checkStarted, .app)
                    environment.log.emit(.stepFinished, .keyStore, fields: LogFields(step: .keyLoad, outcome: .ok, durationMs: 38))
                    environment.log.emit(.checkFailed, .app, fields: LogFields(errorCode: .keyMissing, durationMs: 40))
                }
                let model = LogModel(reader: environment.logReader)
                await model.load()
                content = NSHostingView(rootView: LogView(
                    language: environment.language, model: model).background(.windowBackground))
            case "shelves":
                await environment.protection.load()
                try MasterKey(store: KeychainStore(service: key, account: "master-key")).destroy()
                guard let archive = environment.protection.archive else { return 1 }
                try await Samples.add(to: archive)
                await environment.library.reload()
                let model = ShelfModel()
                model.state.show(environment.library.records, kinds: ItemKind.shelfOrder)
                content = NSHostingView(rootView: ShelvesView(
                    language: environment.language, library: environment.library, preferences: environment.preferences, model: model,
                    results: SearchModel(library: environment.library, preferences: environment.preferences, log: environment.log), copy: {}, search: { _ in }, menu: {}, cardMenu: { _ in })
                    .frame(width: ShelfController.size.width, height: ShelfController.size.height).background(.windowBackground))
            default: return 2
            }
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: content.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
            if options.last == "light" { window.appearance = NSAppearance(named: .aqua) }
            window.contentView = content
            // Lets SwiftUI finish its layout and tasks.
            try await Task.sleep(for: .seconds(1))
            guard let picture = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return 1 }
            content.cacheDisplay(in: content.bounds, to: picture)
            guard let png = picture.representation(using: .png, properties: [:]) else { return 1 }
            try FileHandle.standardOutput.write(contentsOf: png)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
            return 0
        } catch { return 1 }
    }
}
#endif
