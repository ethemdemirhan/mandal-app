#if DEBUG
import AppKit
import Localization
import Observability
import SwiftUI

/// Debug builds only: `--picture <settings|log> <en|tr>` writes a PNG of the window's content to standard output,
/// so its look can be reviewed without the screen. Uses made-up events and separate settings.
enum WindowPicture {
    static let argument = "--picture"

    @MainActor
    static func write(_ options: [String]) async -> Int32 {
        let name = "picture-\(UUID().uuidString)"
        let folder = FileManager.default.temporaryDirectory.appending(path: name)
        guard options.count == 2, let language = AppLanguage(rawValue: options[1]),
              let defaults = UserDefaults(suiteName: name) else { return 2 }
        defer { defaults.removePersistentDomain(forName: name) }
        do {
            let environment = AppEnvironment(defaults: defaults, folder: folder)
            environment.language.selection = language
            let content: NSView
            switch options[0] {
            case "settings":
                content = NSHostingView(rootView: SettingsView(
                    language: environment.language, preferences: environment.preferences).background(.windowBackground))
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
            default: return 2
            }
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: content.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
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
