import Core
import FileSecurity
import Foundation
import Observability
import Observation

/// Content that passed every check.
public struct CapturedItem: Sendable, Equatable {
    public let kind: ItemKind
    /// The text or link. For pictures the text that was recognized in them.
    public let text: String
    public let picture: RawPicture?
    public let sourceApp: String?
    public let date: Date

    public init(kind: ItemKind, text: String, picture: RawPicture? = nil, sourceApp: String?, date: Date) {
        self.kind = kind
        self.text = text
        self.picture = picture
        self.sourceApp = sourceApp
        self.date = date
    }
}

/// Reads formats that could carry an attack. The app connects this to the parser service.
public protocol ContentParser: Sendable {
    func prepareReading() async throws
    func picture(_ data: Data) async throws -> (picture: RawPicture, text: String)
    func plainText(_ data: Data, _ format: RichFormat) async throws -> String
}

public protocol CaptureArchive: Sendable {
    func save(_ item: CapturedItem) async throws
}

/// Watches the clipboard and passes on what may be saved. Any doubt or error means: not saved.
@MainActor
@Observable
public final class CaptureController {
    public enum ReadingState: Sendable { case off, preparing, ready, failed }
    public enum Notice: Sendable, Equatable {
        case saved(ItemKind), sensitive(SensitiveKind), skipped(SkipReason), failed(ErrorCode)
    }

    private struct Job {
        let content: ClipboardContent
        let app: String?
        let date: Date
        let trace: TraceContext
        let start: ContinuousClock.Instant
        var fields: LogFields { LogFields(kind: content.kind, size: SizeBucket(bytes: content.byteCount)) }
    }

    /// Copies that wait while a picture is being read.
    static let maximumWaiting = 20
    static let maximumWaitingBytes = 100_000_000

    /// Nil until the settings are loaded and proven to be genuine. Nothing is captured before that.
    public private(set) var settings: CaptureSettings?
    public private(set) var reading = ReadingState.off
    public private(set) var isSecureInput = false
    public private(set) var lastNotice: Notice?

    public var isWatching: Bool { settings.map { !$0.isPaused && !$0.enabledKinds.isEmpty } ?? false }

    @ObservationIgnored private let reader: ClipboardReader
    @ObservationIgnored private let moment: @MainActor () -> CaptureMoment
    @ObservationIgnored private let parser: any ContentParser
    @ObservationIgnored private let archive: any CaptureArchive
    @ObservationIgnored private let log: EventLog
    @ObservationIgnored private var scanner: SensitiveScanner?
    @ObservationIgnored private var seenCount: Int
    @ObservationIgnored private var waiting: [Job] = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var watcher: Task<Void, Never>?
    @ObservationIgnored private var preparation: Task<Void, Never>?

    public init(
        reader: ClipboardReader, parser: any ContentParser, archive: any CaptureArchive, log: EventLog,
        moment: @escaping @MainActor () -> CaptureMoment
    ) {
        self.reader = reader
        self.parser = parser
        self.archive = archive
        self.log = log
        self.moment = moment
        seenCount = reader.changeCount
    }

    /// Puts settings into use. Copies that were checked with the old ones are dropped.
    public func apply(_ new: CaptureSettings) throws {
        let scanner = try new.scanner()
        let wasWatching = isWatching
        stopWork()
        settings = new
        self.scanner = scanner
        if isWatching, !wasWatching {
            // What was copied while capture was off stays unknown.
            seenCount = reader.changeCount
            log.emit(.captureResumed, .capture, trace: nil)
            startWatching()
        } else if !isWatching, wasWatching {
            watcher?.cancel()
            watcher = nil
            log.emit(.capturePaused, .capture, trace: nil)
        }
        updateReading()
    }

    public func stop() {
        watcher?.cancel()
        watcher = nil
        preparation?.cancel()
        stopWork()
        settings = nil
    }

    private func startWatching() {
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                do { try await Task.sleep(for: .milliseconds(400), tolerance: .milliseconds(150)) } catch { return }
            }
        }
    }

    // MARK: Looking

    /// One look at the clipboard. Costs almost nothing while nothing was copied.
    func look() {
        let moment = moment()
        if isSecureInput != moment.isSecureInput { isSecureInput = moment.isSecureInput }
        guard isWatching, let settings else { return }
        let count = reader.changeCount
        guard count != seenCount else { return }
        seenCount = count
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.captureStarted, .capture, trace: trace)
        do {
            let content = try reader.read(settings, moment)
            let job = Job(content: content, app: moment.frontmost, date: Date(), trace: trace, start: start)
            if content.kind == .image, reading != .ready { throw SkippedError(.ocrNotReady, kind: .image) }
            guard waiting.count < Self.maximumWaiting,
                  waiting.reduce(content.byteCount, { $0 + $1.content.byteCount }) <= Self.maximumWaitingBytes else {
                throw SkippedError(.busy, kind: content.kind)
            }
            waiting.append(job)
            startWork()
        } catch {
            finish(error, trace: trace, start: start, fields: LogFields())
        }
    }

    // MARK: Checking

    private func startWork() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            while let self, !Task.isCancelled, !self.waiting.isEmpty { await self.handle(self.waiting.removeFirst()) }
            if !Task.isCancelled { self?.worker = nil }
        }
    }

    private func stopWork() {
        worker?.cancel()
        worker = nil
        for job in waiting { finish(CancellationError(), trace: job.trace, start: job.start, fields: job.fields) }
        waiting = []
    }

    private func handle(_ job: Job) async {
        guard let scanner else { return finish(CodedError(.internalError), trace: job.trace, start: job.start, fields: job.fields) }
        do {
            let result = try await TraceContext.$current.withValue(job.trace) {
                try await Self.check(job, scanner, parser, archive, log)
            }
            var fields = job.fields
            switch result {
            case nil:
                fields.result = .stored
                note(.saved(job.content.kind))
            case let kind?:
                fields.result = .skipped
                fields.reason = .sensitive
                note(.sensitive(kind))
            }
            fields.durationMs = milliseconds(since: job.start)
            log.emit(.captureCompleted, .capture, trace: job.trace, fields: fields)
        } catch { finish(error, trace: job.trace, start: job.start, fields: job.fields) }
    }

    /// Returns the kind of sensitive data that kept the content from being saved.
    @concurrent
    private nonisolated static func check(
        _ job: Job, _ scanner: SensitiveScanner, _ parser: any ContentParser, _ archive: any CaptureArchive, _ log: EventLog
    ) async throws -> SensitiveKind? {
        var picture: RawPicture?
        let text: String
        switch job.content {
        case .text(let value), .link(let value): text = value
        case .formatted(let data, let format): text = try await parser.plainText(data, format)
        case .picture(let data): (picture, text) = try await parser.picture(data)
        }
        if picture == nil, text.allSatisfy(\.isWhitespace) { throw SkippedError(.empty, kind: job.content.kind) }
        let found = try await log.span(.contentScan, .scanner) {
            // Addresses hide characters behind percent signs.
            let decoded = text.contains("%") ? text.removingPercentEncoding : nil
            return try scanner.find(in: text) ?? decoded.flatMap { try scanner.find(in: $0) }
        }
        if let found { return found }
        try Task.checkCancellation()
        let item = CapturedItem(kind: job.content.kind, text: text, picture: picture, sourceApp: job.app, date: job.date)
        try await log.span(.contentSave, .capture) { try await archive.save(item) }
        return nil
    }

    private func finish(_ error: any Error, trace: TraceContext, start: ContinuousClock.Instant, fields: LogFields) {
        var fields = fields
        fields.durationMs = milliseconds(since: start)
        switch error {
        case let skip as SkippedError:
            fields.kind = skip.kind ?? fields.kind
            fields.result = .skipped
            fields.reason = skip.reason
            if skip.reason != .ownContent { note(.skipped(skip.reason)) }
            log.emit(.captureCompleted, .capture, trace: trace, fields: fields)
        case is CancellationError:
            log.emit(.captureCancelled, .capture, trace: trace, fields: fields)
        default:
            let code = (error as? CodedError)?.code ?? .internalError
            fields.errorCode = code
            note(.failed(code))
            log.emit(.captureFailed, .capture, trace: trace, fields: fields)
        }
    }

    private func note(_ notice: Notice) { if lastNotice != notice { lastNotice = notice } }

    // MARK: Text recognition

    /// Pictures are saved only when they can be searched for sensitive data.
    private func updateReading() {
        guard isWatching, settings?.enabledKinds.contains(.image) == true else {
            preparation?.cancel()
            preparation = nil
            if reading == .preparing { reading = .off }
            return
        }
        guard preparation == nil, reading != .ready else { return }
        reading = .preparing
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.ocrPrepareStarted, .capture, trace: trace)
        preparation = Task { [weak self, parser, log] in
            do {
                try await TraceContext.$current.withValue(trace) { try await parser.prepareReading() }
                log.emit(.ocrPrepareCompleted, .capture, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
                self?.endPreparation(.ready)
            } catch is CancellationError {
                log.emit(.ocrPrepareCancelled, .capture, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
            } catch {
                let code = (error as? CodedError)?.code ?? .internalError
                log.emit(.ocrPrepareFailed, .capture, trace: trace,
                         fields: LogFields(errorCode: code, durationMs: milliseconds(since: start)))
                self?.endPreparation(.failed)
            }
        }
    }

    private func endPreparation(_ state: ReadingState) {
        preparation = nil
        reading = state
    }

    /// For a button beside the message that preparation failed.
    public func retryReading() { if reading == .failed { updateReading() } }
}
