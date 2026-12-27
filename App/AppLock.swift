import AppKit
import Core
import FileSecurity
import Localization
import LocalAuthentication
import Observability
import Observation

/// Asks for Touch ID or the login password before saved content is shown. Only viewing is protected: capture goes on,
/// and the key stays in memory for it.
@MainActor
@Observable
final class AppLock {
    typealias Ask = @MainActor (_ reason: String) async throws -> Void

    private(set) var isAsking = false
    /// Shown beside the switch in Settings.
    private(set) var error: ErrorCode?
    /// Hides everything that shows content.
    @ObservationIgnored var onLock: (() -> Void)?
    @ObservationIgnored private var state = ViewLock()
    @ObservationIgnored private let protection: ProtectionModel
    @ObservationIgnored private let language: LanguageModel
    @ObservationIgnored private let log: EventLog
    @ObservationIgnored private let ask: Ask
    @ObservationIgnored private var idle: Task<Void, Never>?
    @ObservationIgnored private var useMonitor: Any?

    init(protection: ProtectionModel, language: LanguageModel, log: EventLog, ask: @escaping Ask = AppLock.askMacOS) {
        self.protection = protection
        self.language = language
        self.log = log
        self.ask = ask
    }

    /// Also locks when the screen is locked or sleeps, and when another user takes over.
    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(lock), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(lock), name: .init("com.apple.screenIsLocked"), object: nil, suspensionBehavior: .deliverImmediately)
        useMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]) { [weak self] event in
            MainActor.assumeIsolated { self?.used() }
            return event
        }
    }

    var isLocked: Bool {
        state.isEnabled = protection.settings.locksViewing
        return state.isLocked(at: .now)
    }

    @objc func lock() {
        guard protection.settings.locksViewing else { return }
        if !isLocked { log.emit(.viewingLocked, .app, trace: nil) }
        state.lock()
        idle?.cancel()
        idle = nil
        onLock?()
    }

    /// Runs the action at once, or after the user has proven who they are.
    func whenOpen(_ action: @escaping @MainActor () -> Void) {
        guard isLocked else {
            used()
            return action()
        }
        Task { if await prove() { action() } }
    }

    /// Switching the lock on or off needs the same proof, so nobody can switch it off or lock the user out.
    func setEnabled(_ isEnabled: Bool) async {
        guard isEnabled != protection.settings.locksViewing, await prove() else { return }
        protection.change { $0.locksViewing = isEnabled }
        if !isLocked { return }
        state.unlock(at: .now)
        watchIdle()
    }

    private func prove() async -> Bool {
        guard !isAsking else { return false }
        isAsking = true
        error = nil
        defer { isAsking = false }
        let trace = TraceContext.root(), start = ContinuousClock.now
        log.emit(.unlockStarted, .app, trace: trace)
        do {
            try await ask(language.text(.lockReason))
            state.unlock(at: .now)
            watchIdle()
            log.emit(.unlockCompleted, .app, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
            return true
        } catch is CancellationError {
            log.emit(.unlockCancelled, .app, trace: trace, fields: LogFields(durationMs: milliseconds(since: start)))
        } catch {
            self.error = .unlockFailed
            log.emit(.unlockFailed, .app, trace: trace,
                     fields: LogFields(errorCode: .unlockFailed, durationMs: milliseconds(since: start)))
        }
        return false
    }

    private func used() { if protection.settings.locksViewing { state.use(at: .now) } }

    private func watchIdle() {
        idle?.cancel()
        idle = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5), tolerance: .seconds(5)) } catch { return }
                guard let self, self.protection.settings.locksViewing else { return }
                if self.isLocked {
                    self.log.emit(.viewingLocked, .app, trace: nil)
                    self.onLock?()
                    return
                }
            }
        }
    }

    /// macOS shows the window and checks the answer. The app never sees a password or a fingerprint.
    static func askMacOS(_ reason: String) async throws {
        do {
            guard try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) else { throw CodedError(.unlockFailed) }
        } catch let error as LAError where [.userCancel, .appCancel, .systemCancel].contains(error.code) { throw CancellationError() } catch {
            throw CodedError(.unlockFailed)
        }
    }
}
