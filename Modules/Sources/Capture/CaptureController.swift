import Core
import FileSecurity
import Foundation
import Observability
import Observation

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
    public enum FolderState: Sendable { case off, watching, failed }
    public private(set) var folderState = FolderState.off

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
    @ObservationIgnored private var screenshots: (watcher: ScreenshotWatcher, bookmark: Data)?
    /// Apps that were in front lately. A screenshot reaches its folder several seconds after it was taken.
    @ObservationIgnored private var recentApps: [(time: ContinuousClock.Instant, apps: Set<String>)] = []
    private static let screenshotDelay = Duration.seconds(15)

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
        updateFolder()
    }

    public func stop() {
        screenshots?.watcher.stop()
        screenshots = nil
        folderState = .off
        watcher?.cancel()
        watcher = nil
        preparation?.cancel()
        preparation = nil
        if reading == .preparing { reading = .off }
        stopWork()
        settings = nil
        scanner = nil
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
        noteApps(moment.apps)
        guard isWatching, let settings else { return }
        let count = reader.changeCount
        guard count != seenCount else { return }
        seenCount = count
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.captureStarted, .capture, trace: trace)
        do {
            let content = try reader.read(settings, moment)
            try enqueue(Job(content: content, app: moment.frontmost, date: Date(), trace: trace, start: start))
        } catch {
            finish(error, trace: trace, start: start, fields: LogFields())
        }
    }

    private func enqueue(_ job: Job) throws {
        if job.content.kind == .image, reading != .ready { throw SkippedError(.ocrNotReady, kind: .image) }
        guard waiting.count < Self.maximumWaiting,
              waiting.reduce(job.content.byteCount, { $0 + $1.content.byteCount }) <= Self.maximumWaitingBytes else {
            throw SkippedError(.busy, kind: job.content.kind)
        }
        waiting.append(job)
        startWork()
    }

    // MARK: Screenshots

    private func noteApps(_ apps: Set<String>) {
        let now = ContinuousClock.now
        recentApps.removeAll { now - $0.time > Self.screenshotDelay }
        if recentApps.last?.apps != apps { recentApps.append((now, apps)) } else { recentApps[recentApps.count - 1].time = now }
    }

    private func updateFolder() {
        let wanted = isWatching && settings?.enabledKinds.contains(.image) == true ? settings?.screenshotFolder : nil
        guard wanted != screenshots?.bookmark || folderState == .failed else { return }
        screenshots?.watcher.stop()
        screenshots = nil
        folderState = .off
        guard let wanted else { return }
        do {
            screenshots = (try ScreenshotWatcher(bookmark: wanted) { [weak self] in self?.take($0) }, wanted)
            folderState = .watching
        } catch { folderState = .failed }
    }

    /// A screenshot follows the same rules as a copied picture.
    func take(_ result: ScreenshotWatcher.Result) {
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.captureStarted, .capture, trace: trace)
        do {
            guard isWatching, let settings, settings.enabledKinds.contains(.image) else { throw SkippedError(.kindOff, kind: .image) }
            let data = switch result {
            case .picture(let data): data
            case .failed(let code): throw CodedError(code)
            }
            if isSecureInput { throw SkippedError(.secureInput, kind: .image) }
            if recentApps.contains(where: { $0.apps.contains(where: settings.excludes) }) { throw SkippedError(.excludedApp, kind: .image) }
            try enqueue(Job(content: .picture(data), app: nil, date: Date(), trace: trace, start: start))
        } catch {
            finish(error, trace: trace, start: start, fields: LogFields())
        }
    }

    // MARK: Edited pictures

    /// The user asked for this one, so it is also saved while capture is off. The checks are the same.
    public func saveEdited(_ data: Data) async -> Notice {
        let job = Job(content: .picture(data), app: nil, date: Date(), trace: TraceContext.root(), start: ContinuousClock.now)
        log.emit(.captureStarted, .capture, trace: job.trace)
        return await handle(job)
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

    @discardableResult
    private func handle(_ job: Job) async -> Notice {
        guard let scanner else { return finish(CodedError(.internalError), trace: job.trace, start: job.start, fields: job.fields) }
        do {
            let result = try await TraceContext.$current.withValue(job.trace) {
                try await Self.check(job, scanner, parser, archive, log)
            }
            var fields = job.fields
            let notice: Notice
            switch result {
            case nil:
                fields.result = .stored
                notice = .saved(job.content.kind)
            case let kind?:
                fields.result = .skipped
                fields.reason = .sensitive
                notice = .sensitive(kind)
            }
            note(notice)
            fields.durationMs = milliseconds(since: job.start)
            log.emit(.captureCompleted, .capture, trace: job.trace, fields: fields)
            return notice
        } catch { return finish(error, trace: job.trace, start: job.start, fields: job.fields) }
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

    @discardableResult
    private func finish(_ error: any Error, trace: TraceContext, start: ContinuousClock.Instant, fields: LogFields) -> Notice {
        var fields = fields
        fields.durationMs = milliseconds(since: start)
        switch error {
        case let skip as SkippedError:
            fields.kind = skip.kind ?? fields.kind
            fields.result = .skipped
            fields.reason = skip.reason
            if skip.reason != .ownContent { note(.skipped(skip.reason)) }
            log.emit(.captureCompleted, .capture, trace: trace, fields: fields)
            return .skipped(skip.reason)
        case is CancellationError:
            log.emit(.captureCancelled, .capture, trace: trace, fields: fields)
            return .failed(.internalError)
        default:
            let code = (error as? CodedError)?.code ?? .internalError
            fields.errorCode = code
            note(.failed(code))
            log.emit(.captureFailed, .capture, trace: trace, fields: fields)
            return .failed(code)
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
