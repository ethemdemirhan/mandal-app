#if DEBUG
import AppKit
import Capture
import CoreText
import ImageIO
import Core
import FileSecurity
import Localization
import Observability
import ServiceBridge
import Storage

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
                try await checkCapture()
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

    /// Copies made-up content to a private clipboard and follows it through the real service and text recognition.
    @MainActor
    private static func checkCapture() async throws {
        let name = "self-check-\(UUID().uuidString)"
        let folder = FileManager.default.temporaryDirectory.appending(path: name)
        guard let defaults = UserDefaults(suiteName: name) else { throw CodedError(.internalError) }
        let board = NSPasteboard(name: .init(name))
        let environment = AppEnvironment(.init(
            defaults: defaults, logs: folder.appending(path: "Logs"), archive: folder.appending(path: "Archive"),
            keyService: "\(Brand.identifier).\(name)", pasteboard: board,
            moment: { CaptureMoment(apps: [], frontmost: nil, isSecureInput: false) }, extraSinks: [OutputSink()]))
        let key = MasterKey(store: KeychainStore(service: "\(Brand.identifier).\(name)", account: "master-key"))
        defer {
            environment.protection.capture.stop()
            defaults.removePersistentDomain(forName: name)
            board.releaseGlobally()
        }
        do {
            try await captureSamples(environment, board)
        } catch {
            try key.destroy()
            try FileManager.default.removeItem(at: folder)
            throw error
        }
        try key.destroy()
        try FileManager.default.removeItem(at: folder)
    }

    @MainActor
    private static func captureSamples(_ environment: AppEnvironment, _ board: NSPasteboard) async throws {
        let protection = environment.protection, capture = protection.capture
        await protection.load()
        protection.change { $0.enabledKinds = Set(ItemKind.allCases) }
        guard capture.isWatching else { throw CodedError(.internalError) }
        // The first use of a new app can make macOS build its model.
        for _ in 0..<1_200 where capture.reading == .preparing { try await Task.sleep(for: .milliseconds(200)) }
        guard capture.reading == .ready else { throw CodedError(.ocrFailed) }

        let cardNumber = "4111 1111 1111 1111"
        let samples: [(NSPasteboard.PasteboardType, Data, CaptureController.Notice)] = [
            (.string, Data("made-up text".utf8), .saved(.text)),
            (.string, Data(cardNumber.utf8), .sensitive(.card)),
            (.png, try picture("Hello"), .saved(.image)),
            (.png, try picture(cardNumber), .sensitive(.card)),
            (.string, Data("https://example.com/".utf8), .saved(.link)),
            (.png, Data("not a picture".utf8), .failed(.contentDamaged)),
            (.rtf, Data("{\\rtf1\\ansi \(cardNumber)}".utf8), .sensitive(.card)),
            (.html, Data("<p>made-up <b>text</b></p>".utf8), .saved(.text)),
        ]
        for (type, data, expected) in samples {
            board.clearContents()
            let item = NSPasteboardItem()
            item.setData(data, forType: type)
            board.writeObjects([item])
            for _ in 0..<100 where capture.lastNotice != expected { try await Task.sleep(for: .milliseconds(100)) }
            guard capture.lastNotice == expected else { throw CodedError(.internalError) }
        }
        try await checkArchive(protection)
    }

    /// Opens the archive again, as after a restart, and then erases everything.
    @MainActor
    private static func checkArchive(_ protection: ProtectionModel) async throws {
        await protection.load()
        guard let archive = protection.archive else { throw CodedError(.archiveDamaged) }
        let records = await archive.allRecords()
        // The first and the last sample have the same text, so they are one record.
        guard records.map(\.kind) == [.text, .link, .image] else { throw CodedError(.recordMissing) }
        _ = try await archive.picture(of: records[2].id)
        guard try await archive.text(of: records[1].id) == "https://example.com/" else { throw CodedError(.recordDamaged) }
        await protection.eraseEverything()
        guard protection.state == .ready, protection.settings == CaptureSettings(),
              await protection.archive?.allRecords().isEmpty == true else { throw CodedError(.internalError) }
    }

    private static func picture(_ text: String) throws -> Data {
        let data = NSMutableData()
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: 900, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CodedError(.internalError) }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 900, height: 200))
        context.textPosition = CGPoint(x: 40, y: 80)
        let line = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 40)])
        CTLineDraw(CTLineCreateWithAttributedString(line), context)
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
            throw CodedError(.internalError)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CodedError(.internalError) }
        return data as Data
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
