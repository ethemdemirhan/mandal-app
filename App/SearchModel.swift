import Core
import Foundation
import Observability
import Observation
import Search
import Storage

/// One search field. Runs away from the interface; a newer query cancels the older one.
@MainActor
@Observable
final class SearchModel {
    /// Nil while there is no query. Lower numbers fit better.
    private(set) var hits: [UUID: Int]?
    private(set) var error: ErrorCode?
    @ObservationIgnored var onResult: (() -> Void)?
    @ObservationIgnored private var query = ""
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let library: LibraryModel
    @ObservationIgnored private let preferences: PreferencesModel
    @ObservationIgnored private let log: EventLog

    init(library: LibraryModel, preferences: PreferencesModel, log: EventLog) {
        self.library = library
        self.preferences = preferences
        self.log = log
    }

    /// Also call it again after the records or the mode changed.
    func search(_ query: String) {
        task?.cancel()
        self.query = query
        guard !query.allSatisfy(\.isWhitespace) else {
            task = nil
            finish(nil, nil)
            return
        }
        let mode = preferences.searchMode, library = library, log = log
        task = Task { [weak self] in
            let trace = TraceContext.root(), start = ContinuousClock.now
            do {
                let hits = try await library.search(query, mode)
                try Task.checkCancellation()
                log.emit(.searchCompleted, .search, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
                self?.finish(hits, nil)
            } catch is CancellationError {
                log.emit(.searchCancelled, .search, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
            } catch {
                // Canceled just before it would have failed: the newer query decides what is shown.
                let code = (error as? CodedError)?.code ?? .internalError
                log.emit(.searchFailed, .search, trace: trace, fields: LogFields(errorCode: code, durationMs: milliseconds(since: start)))
                if !Task.isCancelled { self?.finish([:], code) }
            }
        }
    }

    func repeatSearch() { if !query.isEmpty { search(query) } }

    /// Enter may be pressed before the result is there. It must act on the new result, not on the old one.
    func waitForResult() async { await task?.value }

    private func finish(_ hits: [UUID: Int]?, _ error: ErrorCode?) {
        self.hits = hits
        self.error = error
        onResult?()
    }
}
