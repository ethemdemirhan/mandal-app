import AppKit
import Capture
import Carbon
import Core
import FileSecurity
import Foundation
import Observability
import Observation
import ServiceBridge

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
    @ObservationIgnored private let log: EventLog
    @ObservationIgnored private var vault: Vault?

    init(key: MasterKey, store: CaptureSettingsStore, capture: CaptureController, log: EventLog) {
        self.key = key
        self.store = store
        self.capture = capture
        self.log = log
    }

    var settings: CaptureSettings { capture.settings ?? CaptureSettings() }

    func load() async {
        state = .loading
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.settingsLoadStarted, .settings, trace: trace)
        do {
            let (vault, settings) = try await TraceContext.$current.withValue(trace) { try await Self.open(key, store, log) }
            try capture.apply(settings)
            self.vault = vault
            state = .ready
            log.emit(.settingsLoadCompleted, .settings, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
        } catch {
            let code = (error as? CodedError)?.code ?? .internalError
            capture.stop()
            vault = nil
            state = .failed(code)
            log.emit(.settingsLoadFailed, .settings, trace: trace,
                     fields: LogFields(errorCode: code, durationMs: milliseconds(since: start)))
        }
    }

    /// The keychain may ask the user, so this must not block the interface.
    @concurrent
    private nonisolated static func open(
        _ key: MasterKey, _ store: CaptureSettingsStore, _ log: EventLog
    ) async throws -> (Vault, CaptureSettings) {
        let vault = try await log.span(.keyLoad, .keyStore) { try key.vault(hasData: store.exists) }
        return (vault, try await log.span(.settingsLoad, .settings) { try store.load(with: vault) })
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

/// Used until the encrypted archive exists. Keeps nothing.
struct NoArchive: CaptureArchive {
    func save(_ item: CapturedItem) async throws {}
}
