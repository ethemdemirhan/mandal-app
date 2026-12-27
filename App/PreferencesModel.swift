import Foundation
import Observability
import Observation

/// Settings that are not sensitive. Security settings do not belong here: they will be stored sealed.
@MainActor
@Observable
final class PreferencesModel {
    static let daysRange = 1...30
    static let megabytesRange = 1...50
    private static let daysKey = "logRetentionDays"
    private static let megabytesKey = "logFileMegabytes"

    var logDays: Int { didSet { if logDays != oldValue { store() } } }
    var logMegabytes: Int { didSet { if logMegabytes != oldValue { store() } } }
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let sink: FileLogSink
    @ObservationIgnored private let log: EventLog

    init(defaults: UserDefaults, sink: FileLogSink, log: EventLog) {
        self.defaults = defaults
        self.sink = sink
        self.log = log
        let standard = FileLogSink.Policy()
        logDays = Self.value(defaults, Self.daysKey, in: Self.daysRange) ?? standard.retentionDays
        logMegabytes = Self.value(defaults, Self.megabytesKey, in: Self.megabytesRange)
            ?? standard.maximumFileBytes / 1_000_000
        apply()
    }

    private static func value(_ defaults: UserDefaults, _ key: String, in range: ClosedRange<Int>) -> Int? {
        let value = defaults.integer(forKey: key)
        return range.contains(value) ? value : nil
    }

    private func apply() {
        sink.policy = .init(maximumFileBytes: logMegabytes * 1_000_000, retentionDays: logDays)
    }

    private func store() {
        defaults.set(logDays, forKey: Self.daysKey)
        defaults.set(logMegabytes, forKey: Self.megabytesKey)
        apply()
        log.emit(.logPolicyChanged, .app, trace: nil)
    }
}
