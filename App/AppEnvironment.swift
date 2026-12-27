import Foundation
import Localization
import Observability
import PeerTrust
import ServiceBridge

/// Long-lived objects, created once.
@MainActor
final class AppEnvironment {
    let log: EventLog
    let language: LanguageModel
    let preferences: PreferencesModel
    let logReader: LogReader

    init(defaults: UserDefaults = .standard, folder: URL = .libraryDirectory.appending(path: "Logs/Events")) {
        let sink = FileLogSink(folder: folder)
        log = EventLog(sinks: [sink, SystemLogSink(subsystem: Brand.identifier)])
        language = LanguageModel(preference: LanguagePreference(defaults: defaults), log: log)
        preferences = PreferencesModel(defaults: defaults, sink: sink, log: log)
        logReader = LogReader(folder: folder)
    }

    /// A requirement that cannot be built becomes one that nothing satisfies, never a missing check.
    nonisolated static func makeServiceClient(log: EventLog) -> ServiceClient {
        ServiceClient(requirement: PeerRequirement.forPeer(identifier: Brand.serviceIdentifier) ?? "never", log: log) {
            NSXPCConnection(serviceName: Brand.serviceIdentifier)
        }
    }
}
