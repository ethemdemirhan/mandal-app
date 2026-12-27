import AppKit
import Capture
import FileSecurity
import Foundation
import Localization
import Observability
import PeerTrust
import ServiceBridge

/// Long-lived objects, created once.
@MainActor
final class AppEnvironment {
    /// Where the app keeps its things. Debug checks use separate places.
    struct Places {
        var defaults = UserDefaults.standard
        var logs = URL.libraryDirectory.appending(path: "Logs/Events")
        var archive = URL.applicationSupportDirectory.appending(path: "Archive")
        var keyService = Brand.identifier
        var pasteboard = NSPasteboard.general
        var moment: (@MainActor () -> CaptureMoment)?
        var extraSinks: [any LogSink] = []
    }

    let log: EventLog
    let language: LanguageModel
    let preferences: PreferencesModel
    let logReader: LogReader
    let protection: ProtectionModel
    private let frontmost = FrontmostApps()

    init(_ places: Places = Places()) {
        let sink = FileLogSink(folder: places.logs)
        log = EventLog(sinks: [sink, SystemLogSink(subsystem: Brand.identifier)] + places.extraSinks)
        language = LanguageModel(preference: LanguagePreference(defaults: places.defaults), log: log)
        preferences = PreferencesModel(defaults: places.defaults, sink: sink, log: log)
        logReader = LogReader(folder: places.logs)
        let capture = CaptureController(
            reader: ClipboardReader(places.pasteboard), parser: ServiceParser(client: Self.makeServiceClient(log: log)),
            archive: NoArchive(), log: log, moment: places.moment ?? { [frontmost] in frontmost.moment() })
        protection = ProtectionModel(
            key: MasterKey(store: KeychainStore(service: places.keyService, account: "master-key")),
            store: CaptureSettingsStore(url: places.archive.appending(path: "settings")), capture: capture, log: log)
    }

    /// A requirement that cannot be built becomes one that nothing satisfies, never a missing check.
    nonisolated static func makeServiceClient(log: EventLog) -> ServiceClient {
        ServiceClient(requirement: PeerRequirement.forPeer(identifier: Brand.serviceIdentifier) ?? "never", log: log) {
            NSXPCConnection(serviceName: Brand.serviceIdentifier)
        }
    }
}
