import AppKit
import Capture
import Carbon
import Core
import FileSecurity
import Foundation
import Observability
import Observation
import os
import ServiceBridge
import Storage

/// Loads the key and the protected settings, and keeps capture in step with them.
@MainActor
@Observable
final class ProtectionModel {
    enum State: Equatable { case loading, ready, failed(ErrorCode) }

    private(set) var state = State.loading
    /// The last change that could not be used or saved.
    private(set) var changeError: ErrorCode?
    let capture: CaptureController
    @ObservationIgnored private let key: MasterKey
    @ObservationIgnored private let store: CaptureSettingsStore
    @ObservationIgnored let log: EventLog
    @ObservationIgnored private var vault: Vault?
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let gate: ArchiveGate
    @ObservationIgnored private var cleaner: Task<Void, Never>?
    /// Nil while the archive is closed.
    private(set) var archive: Archive? { didSet { onArchiveChange?() } }
    /// The lists read the archive again after this.
    @ObservationIgnored var onArchiveChange: (() -> Void)?

    init(key: MasterKey, folder: URL, gate: ArchiveGate, capture: CaptureController, log: EventLog) {
        self.key = key
        self.folder = folder
        self.gate = gate
        store = CaptureSettingsStore(url: folder.appending(path: "settings"))
        self.capture = capture
        self.log = log
    }

    var settings: CaptureSettings { capture.settings ?? CaptureSettings() }

    func load() async {
        state = .loading
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.settingsLoadStarted, .settings, trace: trace)
        do {
            let opened = try await TraceContext.$current.withValue(trace) { try await Self.open(key, store, folder, log) }
            gate.use(opened.archive)
            try capture.apply(opened.settings)
            vault = opened.vault
            archive = opened.archive
            state = .ready
            startCleaning()
            log.emit(.settingsLoadCompleted, .settings, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
        } catch {
            let code = (error as? CodedError)?.code ?? .internalError
            close()
            state = .failed(code)
            log.emit(.settingsLoadFailed, .settings, trace: trace,
                     fields: LogFields(errorCode: code, durationMs: milliseconds(since: start)))
        }
    }

    private struct Opened: Sendable { let vault: Vault, settings: CaptureSettings, archive: Archive }

    /// The keychain may ask the user, so this must not block the interface.
    @concurrent
    private nonisolated static func open(
        _ key: MasterKey, _ store: CaptureSettingsStore, _ folder: URL, _ log: EventLog
    ) async throws -> Opened {
        let vault = try await log.span(.keyLoad, .keyStore) { try key.vault(hasData: store.exists || Archive.exists(in: folder)) }
        let settings = try await log.span(.settingsLoad, .settings) { try store.load(with: vault) }
        let archive = try await log.span(.archiveOpen, .archive) { try Archive(folder: folder, vault: vault) }
        let damaged = await archive.damagedCount
        if damaged > 0 { log.emit(.recordsDamaged, .archive, fields: LogFields(errorCode: .recordDamaged, recordCount: damaged)) }
        return Opened(vault: vault, settings: settings, archive: archive)
    }

    private func close() {
        cleaner?.cancel()
        cleaner = nil
        capture.stop()
        gate.use(nil)
        archive = nil
        vault = nil
    }

    // MARK: Archive

    /// Runs one change of the archive as its own operation with one result.
    @discardableResult
    func perform<Value: Sendable>(_ step: LogStep, _ body: @Sendable () async throws -> Value) async -> Result<Value, CodedError> {
        await Self.perform(step, log, body)
    }

    /// For work that must not wait for the main thread.
    nonisolated static func perform<Value: Sendable>(
        _ step: LogStep, _ log: EventLog, _ body: @Sendable () async throws -> Value
    ) async -> Result<Value, CodedError> {
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.archiveAccessStarted, .archive, trace: trace)
        do {
            let value = try await TraceContext.$current.withValue(trace) { try await log.span(step, .archive, body) }
            log.emit(.archiveAccessCompleted, .archive, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
            return .success(value)
        } catch is CancellationError {
            log.emit(.archiveAccessCancelled, .archive, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
            return .failure(CodedError(.internalError))
        } catch {
            let error = error as? CodedError ?? CodedError(.internalError)
            log.emit(.archiveAccessFailed, .archive, trace: trace,
                     fields: LogFields(errorCode: error.code, durationMs: milliseconds(since: start)))
            return .failure(error)
        }
    }

    private func startCleaning() {
        cleaner?.cancel()
        cleaner = Task { [weak self] in
            while !Task.isCancelled {
                if let self, let archive {
                    let days = settings.retentionDays
                    await perform(.archiveClean) { _ = try await archive.clean(days) }
                    onArchiveChange?()
                }
                do { try await Task.sleep(for: .seconds(3_600), tolerance: .seconds(300)) } catch { return }
            }
        }
    }

    /// The key goes first: without it every copy of the files, also in a backup, is worthless.
    func eraseEverything() async {
        close()
        state = .loading
        let key = key, folder = folder
        let result = await perform(.archiveErase) {
            try key.destroy()
            try Archive.erase(folder)
        }
        if case .failure(let error) = result { state = .failed(error.code) } else { await load() }
    }

    /// Saves first. A change that is used but not saved would silently disappear with the next start.
    func change(_ edit: (inout CaptureSettings) -> Void) {
        guard state == .ready, let vault, var new = capture.settings else { return }
        edit(&new)
        guard new != capture.settings else { return }
        do {
            _ = try new.scanner()
            try store.save(new, with: vault)
            try capture.apply(new)
            changeError = nil
            log.emit(.securitySettingsChanged, .settings, trace: nil)
        } catch {
            changeError = (error as? CodedError)?.code ?? .internalError
        }
    }

    func report(_ code: ErrorCode) { changeError = code }

    func resetSettings() async {
        do { try store.delete() } catch {
            state = .failed((error as? CodedError)?.code ?? .internalError)
            return
        }
        await load()
    }
}

/// Remembers every app that was in front since the last look at the clipboard.
@MainActor
final class FrontmostApps {
    private var apps: Set<String> = []
    private var observer: (any NSObjectProtocol)?

    init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.note() } }
        note()
    }

    private func note() { if let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier { apps.insert(app) } }

    func moment() -> CaptureMoment {
        note()
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        defer { apps = frontmost.map { [$0] } ?? [] }
        return CaptureMoment(apps: apps, frontmost: frontmost, isSecureInput: IsSecureEventInputEnabled())
    }
}

struct ServiceParser: ContentParser {
    let client: ServiceClient

    /// macOS builds its recognition model at the first use, which can take minutes.
    func prepareReading() async throws { try await client.perform(.prepareReading, timeout: .seconds(300)) }

    func picture(_ data: Data) async throws -> (picture: RawPicture, text: String) {
        let result = try await client.perform(.picture, payload: data, timeout: .seconds(30))
        guard let picture = result.picture, let text = result.text else { throw CodedError(.serviceProtocolError) }
        return (picture, text)
    }

    func plainText(_ data: Data, _ format: RichFormat) async throws -> String {
        let action: ServiceAction = switch format { case .rtf: .richText; case .html: .html }
        guard let text = try await client.perform(action, payload: data, timeout: .seconds(10)).text else {
            throw CodedError(.serviceProtocolError)
        }
        return text
    }
}

/// Passes checked content on to the archive that is open at that moment.
final class ArchiveGate: CaptureArchive {
    private let onSave: @Sendable () -> Void
    private let archive = OSAllocatedUnfairLock<Archive?>(initialState: nil)

    func use(_ archive: Archive?) { self.archive.withLock { $0 = archive } }

    func save(_ item: CapturedItem) async throws {
        guard let archive = archive.withLock({ $0 }) else { throw CodedError(.archiveDamaged) }
        try await archive.add(item)
        onSave()
    }

    init(onSave: @escaping @Sendable () -> Void) { self.onSave = onSave }
}
