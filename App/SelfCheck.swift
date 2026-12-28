#if DEBUG
import AppKit
import Capture
import CoreText
import ImageIO
import Core
import FileSecurity
import Localization
import Markup
import Observability
import ServiceBridge
import Shelves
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

    /// What the made-up Touch ID window answers. The real one needs a person.
    @MainActor private static var answer: Result<Void, any Error> = .success(())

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
            moment: { CaptureMoment(apps: [], frontmost: nil, isSecureInput: false) }, extraSinks: [OutputSink()],
            ask: { _ in try answer.get() }))
        let key = MasterKey(store: KeychainStore(service: "\(Brand.identifier).\(name)", account: "master-key"))
        defer {
            environment.protection.capture.stop()
            defaults.removePersistentDomain(forName: name)
            board.releaseGlobally()
        }
        do {
            // The see-through shelves are on at first, and the choice is kept.
            guard environment.preferences.hasClearShelves else { throw CodedError(.internalError) }
            environment.preferences.hasClearShelves = false
            guard defaults.object(forKey: "hasClearShelves") as? Bool == false else { throw CodedError(.internalError) }
            environment.preferences.hasClearShelves = true
            try await captureSamples(environment, board)
            try checkFiles(folder)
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
        try await checkShelves(environment, board)
        try await checkLog(environment)
    }

    /// The columns of the log can be sorted in both directions.
    @MainActor
    private static func checkLog(_ environment: AppEnvironment) async throws {
        let model = LogModel(reader: environment.logReader)
        await model.load()
        let ids = Set(model.entries.map(\.id))
        model.order = [KeyPathComparator(\.duration)]
        let rising = model.entries.map(\.duration)
        model.order = [KeyPathComparator(\.duration, order: .reverse)]
        let falling = model.entries.map(\.duration)
        guard Set(rising).count > 1, rising == rising.sorted(), falling == rising.reversed(), Set(model.entries.map(\.id)) == ids else {
            throw CodedError(.internalError)
        }
        // Opened again, the newest event is on top, whatever was chosen before.
        await model.open()
        guard model.entries.count > 1, model.entries.map(\.id) == model.entries.map(\.id).sorted(by: >),
              let newest = model.entries.first, model.entries.allSatisfy({ $0.time <= newest.time }) else { throw CodedError(.internalError) }
    }

    /// Presses every key of the shelves and looks at what happened, with made-up copies.
    @MainActor
    private static func checkShelves(_ environment: AppEnvironment, _ board: NSPasteboard) async throws {
        guard let archive = environment.protection.archive else { throw CodedError(.archiveDamaged) }
        try await Samples.add(to: archive)
        await environment.library.reload()
        let library = environment.library, total = library.records.count
        let shelves = ShelfController(environment: environment), model = shelves.model

        func press(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) throws {
            guard let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) else {
                throw CodedError(.internalError)
            }
            shelves.press(event)
        }
        func expect(_ step: Int, _ condition: () -> Bool) async throws {
            for _ in 0..<40 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
            guard condition() else {
                try FileHandle.standardError.write(contentsOf: Data("shelves: step \(step) failed\n".utf8))
                throw CodedError(.internalError)
            }
        }
        let right = "\u{F703}", down = "\u{F701}"
        shelves.toggle()
        try await expect(1) { shelves.isOpen && model.state.focused != nil }
        let first = model.state.focus
        try press(124, right)
        try await expect(2) { model.state.focus != first }
        try press(125, down)
        try await expect(3) { model.state.focused?.kind == .link }
        try press(49, " ")
        try await expect(4) { model.preview != nil }
        try press(53, "\u{1B}")
        try await expect(5) { model.preview == nil && shelves.isOpen }
        try press(49, " ")
        try await expect(6) { model.preview != nil }
        shelves.type("tasrim")
        try await expect(7) { model.preview == nil && model.state.selected.count == 1 }
        try press(53, "\u{1B}")
        try await expect(8) { model.state.query.isEmpty && shelves.isOpen }
        try press(0, "a", .command)
        try await expect(9) { model.state.selected.count > 1 }
        let deleted = model.state.selected.count
        try press(51, "\u{7F}")
        // Looks at every chance, not every 50 ms: Undo must be ready as soon as the cards are gone.
        let limit = ContinuousClock.now + .seconds(2)
        while library.records.filter({ $0.trashedAt == nil }).count == total, .now < limit { await Task.yield() }
        let isReady = library.canUndo
        try await expect(31) { isReady }
        try await expect(10) { library.records.filter { $0.trashedAt == nil }.count == total - deleted }
        try press(6, "z", .command)
        try await expect(11) { library.records.filter { $0.trashedAt == nil }.count == total }
        // A right click on another card acts on that card alone. Its menu can pin.
        guard let other = library.records.first(where: { !$0.isPinned && !model.state.selection.contains($0.id) }) else { throw CodedError(.recordMissing) }
        let pin = environment.language.text(.actionPin), menu = shelves.makeMenu(for: other.id)
        try await expect(32) { model.state.selection == [other.id] }
        guard let index = menu.items.firstIndex(where: { $0.title == pin && $0.isEnabled }) else { throw CodedError(.internalError) }
        menu.performActionForItem(at: index)
        try await expect(33) { library.records.first { $0.id == other.id }?.isPinned == true }
        shelves.type("tasrim")
        // At once, before the search can be finished: the copy must still be the found text.
        let expected = "Tasarım dosyası hazır, onay bekliyor"
        try press(8, "c", .command)
        try await expect(12) { board.string(forType: .string) == expected && shelves.isOpen }
        board.clearContents()
        try press(36, "\r")
        try await expect(13) { !shelves.isOpen && board.string(forType: .string) == expected }
        // Its own copy must not come back as a new record.
        try await Task.sleep(for: .seconds(1))
        let isMarked = board.types?.contains(ClipboardReader.ownMark) == true
        try await expect(14) { isMarked && library.records.count == total }
        shelves.toggle()
        try await expect(15) { shelves.isOpen && model.state.query.isEmpty }
        // The shelves cover the screen, and VoiceOver hears about the arrow keys.
        try await expect(34) { shelves.coversScreen }
        guard let text = model.state.focused else { throw CodedError(.recordMissing) }
        try press(124, right)
        try await expect(35) { model.state.focused.map { shelves.announced == CardView.label($0, environment.language.text) && $0.id != text.id } == true }
        // A click with ⌘ on a card selects it and leaves the shelves open. A click beside the cards closes them.
        try await expect(40) { shelves.center(of: text) != nil }
        guard let center = shelves.center(of: text), let screen = NSScreen.main?.frame else { throw CodedError(.internalError) }
        try shelves.click(center, .command)
        try await expect(36) { model.state.selected.count == 2 }
        try await Task.sleep(for: .milliseconds(400))
        try await expect(37) { shelves.isOpen }
        // The search field is in the middle under the menu bar.
        try shelves.click(NSPoint(x: screen.midX, y: (NSScreen.main?.visibleFrame.maxY ?? 0) - 32))
        try await Task.sleep(for: .milliseconds(400))
        try await expect(41) { shelves.isOpen }
        try shelves.click(NSPoint(x: screen.minX + 8, y: screen.midY))
        try await expect(38) { !shelves.isOpen }
        shelves.toggle()
        guard let link = library.records.first(where: { $0.kind == .link }) else { throw CodedError(.recordMissing) }
        try await expect(39) { shelves.center(of: link) != nil }
        // The empty end of the line of links.
        try shelves.click(NSPoint(x: screen.maxX - 60, y: shelves.center(of: link)?.y ?? 0))
        try await expect(42) { !shelves.isOpen }
        shelves.toggle()
        try await expect(43) { shelves.isOpen }
        try press(53, "\u{1B}")
        try await expect(16) { !shelves.isOpen }

        try await checkDragging(environment)
        try await checkExport(library)
        try await checkEditor(environment, expect)
        try await checkLock(environment, shelves, expect)
    }

    /// Looks for the made-up texts in every file that this app can write: archive, logs, preferences, caches, saved windows.
    private static func checkFiles(_ folder: URL) throws {
        let texts = ["made-up", "https://example.com/", "blue folder", "Tasarım", "Read later", "Garden", "sample picture", "tasrim"]
        let needles = texts.flatMap { text in [Data(text.utf8), text.data(using: .utf16LittleEndian) ?? Data(text.utf8)] }
        // Proves that the search works: the log has this in plain text.
        let control = Data("step.finished".utf8)
        var files = 0, hasControl = false
        for root in [URL(filePath: NSHomeDirectory()), FileManager.default.temporaryDirectory] {
            guard let list = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isRegularFileKey], errorHandler: { _, _ in true }) else { throw CodedError(.fileReadFailed) }
            for case let url as URL in list where try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                files += 1
                if data.range(of: control) != nil { hasControl = true }
                if needles.contains(where: { data.range(of: $0) != nil }) {
                    try FileHandle.standardError.write(contentsOf: Data("files: plain text in \(url.lastPathComponent)\n".utf8))
                    throw CodedError(.internalError)
                }
            }
        }
        guard files > 3, hasControl else { throw CodedError(.fileReadFailed) }
        guard let own = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { throw CodedError(.fileReadFailed) }
        for case let url as URL in own {
            let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int ?? 0o777
            guard mode & 0o077 == 0 else {
                try FileHandle.standardError.write(contentsOf: Data("files: open to others: \(url.lastPathComponent)\n".utf8))
                throw CodedError(.internalError)
            }
        }
        try FileHandle.standardError.write(contentsOf: Data("files: \(files) searched\n".utf8))
    }

    /// Nothing opens without the right answer, and locking hides what is open.
    @MainActor
    private static func checkLock(
        _ environment: AppEnvironment, _ shelves: ShelfController, _ expect: (Int, () -> Bool) async throws -> Void
    ) async throws {
        let lock = environment.lock, protection = environment.protection
        lock.onLock = { shelves.close() }
        answer = .failure(CodedError(.unlockFailed))
        await lock.setEnabled(true)
        try await expect(20) { !protection.settings.locksViewing && lock.error == .unlockFailed }
        answer = .success(())
        await lock.setEnabled(true)
        try await expect(21) { protection.settings.locksViewing && !lock.isLocked && lock.error == nil }
        shelves.toggle()
        try await expect(22) { shelves.isOpen }
        lock.lock()
        try await expect(23) { !shelves.isOpen && lock.isLocked }
        for refusal in [CancellationError(), CodedError(.unlockFailed)] as [any Error] {
            answer = .failure(refusal)
            shelves.toggle()
            try await Task.sleep(for: .milliseconds(200))
            try await expect(24) { !shelves.isOpen && lock.isLocked && !lock.isAsking }
        }
        await lock.setEnabled(false)
        try await expect(25) { protection.settings.locksViewing }
        answer = .success(())
        shelves.toggle()
        try await expect(26) { shelves.isOpen && !lock.isLocked }
        // The window for Touch ID gives the keyboard back to another app while it disappears.
        let resign = Notification(name: NSWindow.didResignKeyNotification)
        shelves.windowDidResignKey(resign)
        try await Task.sleep(for: .milliseconds(300))
        try await expect(28) { shelves.isOpen }
        shelves.close()
        shelves.toggle()
        try await expect(29) { shelves.isOpen }
        // Without a question before, another window in front closes them at once.
        shelves.windowDidResignKey(resign)
        try await expect(30) { !shelves.isOpen }
        await lock.setEnabled(false)
        try await expect(27) { !protection.settings.locksViewing && !lock.isLocked }
    }

    /// Draws on a picture, undoes it with the menu command and saves the result as a new record.
    @MainActor
    private static func checkEditor(_ environment: AppEnvironment, _ expect: (Int, () -> Bool) async throws -> Void) async throws {
        let library = environment.library, editors = EditorWindows(environment: environment), total = library.records.count
        guard let record = library.records.first(where: { $0.kind == .image }), let original = await library.picture(of: record.id) else {
            throw CodedError(.recordMissing)
        }
        editors.open(record)
        try await expect(17) { editors.models.count == 1 }
        guard let (window, model) = editors.models.first else { throw CodedError(.internalError) }
        let corner = CGPoint(x: original.width / 2, y: original.height / 2)
        model.markup.add(Mark(.cover(.zero, corner), .red))
        model.markup.crop(from: .zero, to: corner)
        // The menu asks first whether the command is possible, and only then sends it.
        let undo = NSMenuItem(title: "", action: .undoCommand, keyEquivalent: "")
        if window.validateMenuItem(undo) { _ = window.tryToPerform(.undoCommand, with: nil) }
        try await expect(18) { model.markup.crop == nil && model.markup.marks.count == 1 }
        await model.save()
        try await expect(19) { library.records.count == total + 1 && editors.models.isEmpty }
        guard let result = library.records.first(where: { $0.kind == .image }), result.id != record.id,
              let edited = await library.picture(of: result.id), edited.pixels.prefix(4) == Data([0, 0, 0, 255]), edited != original,
              await library.picture(of: record.id) == original else { throw CodedError(.recordDamaged) }
    }

    /// Exports twice into the same folder: everything arrives readable and nothing is overwritten.
    @MainActor
    private static func checkExport(_ library: LibraryModel) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            for round in 1...2 {
                await library.export(library.records, to: folder, fallback: [:])
                let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                guard library.lastError == nil, files.count == round * library.records.count else { throw CodedError(.exportFailed) }
                let texts = try files.filter { $0.pathExtension == "txt" }.map { try String(contentsOf: $0, encoding: .utf8) }
                guard library.records.filter({ $0.kind != .image }).allSatisfy({ record in texts.contains { $0.hasPrefix(record.excerpt) } }) else {
                    throw CodedError(.exportFailed)
                }
            }
            await library.export(library.records, to: folder.appending(path: "missing"), fallback: [:])
            guard library.lastError == .exportFailed else { throw CodedError(.internalError) }
        } catch {
            try FileManager.default.removeItem(at: folder)
            throw error
        }
        try FileManager.default.removeItem(at: folder)
    }

    /// What other apps receive when several cards are dropped on them, and a card that is moved on its shelf.
    @MainActor
    private static func checkDragging(_ environment: AppEnvironment) async throws {
        let library = environment.library, text = environment.language.text
        let pictures = library.records.filter { $0.kind == .image }, texts = library.records.filter { $0.kind == .text }
        guard pictures.count > 1, texts.count > 2, let drag = library.dragged(pictures, text), let words = library.dragged(texts, text) else {
            throw CodedError(.recordMissing)
        }
        let board = NSPasteboard(name: .init("self-check-drag-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        guard board.writeObjects(drag.items.map(\.writer)), board.pasteboardItems?.count == pictures.count,
              board.pasteboardItems?.allSatisfy({ $0.data(forType: .png).map { NSBitmapImageRep(data: $0) != nil } == true }) == true else {
            throw CodedError(.recordDamaged)
        }
        // Finder asks for files. All of them must arrive, each under its own name.
        let folder = FileManager.default.temporaryDirectory.appending(path: "self-check-drag-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { do { try FileManager.default.removeItem(at: folder) } catch { environment.library.report(.fileWriteFailed) } }
        for item in drag.items {
            guard let picture = item.writer as? DraggedPicture else { throw CodedError(.internalError) }
            let url = folder.appending(path: picture.filePromiseProvider(picture, fileNameForType: "public.png"))
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                picture.filePromiseProvider(picture, writePromiseTo: url) { error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            }
        }
        guard try FileManager.default.contentsOfDirectory(atPath: folder.path).count == pictures.count else { throw CodedError(.exportFailed) }
        board.clearContents()
        guard board.writeObjects(words.items.map(\.writer)), board.pasteboardItems?.compactMap({ $0.string(forType: .string) }) == texts.map(\.excerpt) else {
            throw CodedError(.recordDamaged)
        }

        func state() -> ShelfState {
            var state = ShelfState()
            state.show(library.records, kinds: ItemKind.shelfOrder)
            return state
        }
        func shown() -> [UUID] { state().shelves.first { $0.kind == .text }?.records.filter { !$0.isPinned }.map(\.id) ?? [] }
        let before = shown()
        guard let last = before.last, let first = before.first, last != first else { throw CodedError(.recordMissing) }
        await library.arrange(state().positions(moving: [last], beside: first, after: false))
        guard shown() == [last] + before.dropLast() else { throw CodedError(.internalError) }
        await library.undo()
        guard shown() == before else { throw CodedError(.internalError) }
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
