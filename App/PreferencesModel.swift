import Core
import Foundation
import Observability
import Observation
import Search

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
    var shelves: Set<ItemKind> { didSet { if shelves != oldValue { store() } } }
    var shortcut: Shortcut { didSet { if shortcut != oldValue { store(); onShortcutChange?() } } }
    var searchMode: SearchMode { didSet { if searchMode != oldValue { store() } } }
    var opensAtEdge: Bool { didSet { if opensAtEdge != oldValue { store() } } }
    /// Shows only the lines and cards, without a panel behind them.
    var hasClearShelves: Bool { didSet { if hasClearShelves != oldValue { store() } } }
    /// Set by the owner of the shortcut when macOS refuses it.
    var isShortcutTaken = false
    @ObservationIgnored var onShortcutChange: (() -> Void)?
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
        shelves = Set((defaults.stringArray(forKey: "shelves") ?? ItemKind.allCases.map(\.rawValue)).compactMap(ItemKind.init))
        shortcut = defaults.string(forKey: "shortcut").flatMap(Shortcut.init) ?? .controlOptionV
        searchMode = defaults.string(forKey: "searchMode").flatMap(SearchMode.init) ?? .fuzzy
        opensAtEdge = defaults.object(forKey: "opensAtEdge") as? Bool ?? true
        hasClearShelves = defaults.object(forKey: "hasClearShelves") as? Bool ?? true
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
        defaults.set(shelves.map(\.rawValue).sorted(), forKey: "shelves")
        defaults.set(shortcut.rawValue, forKey: "shortcut")
        defaults.set(searchMode.rawValue, forKey: "searchMode")
        defaults.set(opensAtEdge, forKey: "opensAtEdge")
        defaults.set(hasClearShelves, forKey: "hasClearShelves")
        apply()
        log.emit(.logPolicyChanged, .app, trace: nil)
    }
}
