#if DEBUG
import AppKit
import Core
import FileSecurity
import Localization
import Observability
import ServiceBridge

/// Debug builds only: `--self-check` uses the real keychain, Secure Enclave and XPC service with made-up data
/// and writes the resulting log lines to standard output. It never touches the user's key or settings.
enum SelfCheck {
    static let argument = "--self-check"

    private struct OutputSink: LogSink {
        func write(_ record: LogRecord) -> Bool {
            do {
                var line = try record.jsonLine()
                line.append(0x0A)
                try FileHandle.standardOutput.write(contentsOf: line)
                return true
            } catch { return false }
        }
    }

    @MainActor
    static func run() async -> Int32 {
        let log = EventLog(sinks: [OutputSink()])
        return await TraceContext.$current.withValue(.root()) {
            log.emit(.checkStarted, .app)
            let start = ContinuousClock.now
            do {
                try await checkKey(log)
                try await AppEnvironment.makeServiceClient(log: log).perform(.check, timeout: .seconds(20))
                guard checkTexts() else { throw CodedError(.internalError) }
                log.emit(.checkCompleted, .app, fields: LogFields(durationMs: milliseconds(since: start)))
                return 0
            } catch {
                let code = (error as? CodedError)?.code ?? .internalError
                log.emit(.checkFailed, .app, fields: LogFields(errorCode: code, durationMs: milliseconds(since: start)))
                return 1
            }
        }
    }

    private static func checkKey(_ log: EventLog) async throws {
        let key = MasterKey(store: KeychainStore(service: Brand.identifier + ".self-check", account: UUID().uuidString))
        let context = SealContext(.content, record: UUID(), schema: 1)
        let sample = Data("made-up text".utf8)
        do {
            let vault = try await log.span(.keyLoad, .keyStore) { try key.vault(hasData: false) }
            let sealed = try await log.span(.recordSeal, .vault) { try vault.seal(sample, for: context) }
            // Loaded again, as after a restart.
            let opened = try await log.span(.recordOpen, .vault) { try key.vault(hasData: true).open(sealed, for: context) }
            guard opened == sample else { throw CodedError(.recordDamaged) }
        } catch {
            try key.destroy()
            throw error
        }
        try await log.span(.keyErase, .keyStore) { try key.destroy() }
        do { _ = try key.vault(hasData: true) } catch let error as CodedError where error.code == .keyMissing { return }
        throw CodedError(.internalError)
    }

    /// The compiled tables of this bundle, not the source file that the unit tests read.
    private static func checkTexts() -> Bool {
        AppLanguage.allCases.allSatisfy { language in
            let text = Translator(language: language, bundle: .main)
            return TextKey.allCases.allSatisfy { text($0) != $0.rawValue }
                && ErrorCode.allCases.allSatisfy { text.explanation($0) != $0.rawValue }
        }
    }
}
#endif
