import AppKit
import Capture
import Core
import ImageIO
import Localization
import Observability
import Observation
import Search
import Shelves
import Storage

/// The archive as the interface sees it. Every change goes to the disk first and is then read back.
@MainActor
@Observable
final class LibraryModel {
    private(set) var records: [Record] = []
    private(set) var folders: [Folder] = []
    private(set) var lastError: ErrorCode?
    private(set) var canUndo = false
    /// Goes up whenever records or folders were read again.
    private(set) var version = 0
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var undoSteps: [[Record]] = []
    @ObservationIgnored private let protection: ProtectionModel
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private let thumbnails = NSCache<NSUUID, NSImage>()
    private static let maximumUndoSteps = 20
    @ObservationIgnored private let engine = SearchEngine()
    @ObservationIgnored private var indexing: Task<Void, Never>?

    init(protection: ProtectionModel, saves: AsyncStream<Void>, pasteboard: NSPasteboard) {
        self.protection = protection
        self.pasteboard = pasteboard
        thumbnails.countLimit = 150
        protection.onArchiveChange = { [weak self] in Task { await self?.reload() } }
        Task { [weak self] in for await _ in saves { await self?.reload() } }
    }

    func reload() async {
        guard let archive = protection.archive else {
            records = []
            folders = []
            undoSteps = []
            canUndo = false
            thumbnails.removeAllObjects()
            version += 1
            index()
            onChange?()
            return
        }
        records = await archive.allRecords()
        folders = await archive.allFolders()
        version += 1
        index()
        onChange?()
    }

    func report(_ code: ErrorCode) { lastError = code }

    // MARK: Changing

    /// `ids` are the records that Undo brings back to how they are now.
    @discardableResult
    func change(undoing ids: Set<UUID>? = nil, _ body: @escaping @Sendable (Archive) async throws -> Void) async -> Bool {
        guard let archive = protection.archive else { return false }
        let before = ids.map { ids in records.filter { ids.contains($0.id) } }
        let result = await protection.perform(.archiveUpdate) { try await body(archive) }
        // Before the list changes on the screen, or ⌘Z right after it would do nothing.
        if case .success = result, let before {
            undoSteps = (undoSteps + [before]).suffix(Self.maximumUndoSteps)
            canUndo = true
        }
        await reload()
        guard case .success = result else {
            if case .failure(let error) = result { lastError = error.code }
            return false
        }
        lastError = nil
        return true
    }

    func undo() async {
        guard let step = undoSteps.popLast() else { return }
        canUndo = !undoSteps.isEmpty
        await change { try await $0.revert(to: step) }
    }

    func trash(_ ids: Set<UUID>) async { await change(undoing: ids) { try await $0.moveToTrash(ids) } }

    /// Pins everything, or unpins when everything is pinned already.
    func togglePin(_ records: [Record]) async {
        let ids = Set(records.map(\.id)), pin = !records.allSatisfy(\.isPinned)
        await change(undoing: ids) { try await $0.update(ids) { $0.isPinned = pin } }
    }

    /// Moves cards on their shelf.
    func arrange(_ positions: [UUID: Date]) async {
        let ids = Set(positions.keys)
        await change(undoing: ids) { try await $0.update(ids) { $0.position = positions[$0.id] } }
    }

    // MARK: Searching

    private func index() {
        let documents = records.map { SearchDocument(id: $0.id, fields: [$0.name, $0.note, $0.tags.joined(separator: "\n"), $0.excerpt]) }
        let engine = engine, earlier = indexing
        // One after the other, or an older list could replace a newer one.
        indexing = Task {
            await earlier?.value
            await engine.update(documents)
        }
    }

    func search(_ query: String, _ mode: SearchMode) async throws -> [UUID: Int]? {
        await indexing?.value
        return try await engine.search(query, mode)
    }

    // MARK: Reading

    func text(of id: UUID) async -> String? { await read { try await $0.text(of: id) } }
    func picture(of id: UUID) async -> RawPicture? { await read { try await $0.picture(of: id) } }

    func thumbnail(of id: UUID) async -> NSImage? {
        if let image = thumbnails.object(forKey: id as NSUUID) { return image }
        guard let archive = protection.archive else { return nil }
        do {
            let picture = try await archive.thumbnail(of: id)
            let image = NSImage(cgImage: try picture.image(), size: NSSize(width: picture.width / 2, height: picture.height / 2))
            thumbnails.setObject(image, forKey: id as NSUUID)
            return image
        } catch {
            lastError = (error as? CodedError)?.code ?? .internalError
            return nil
        }
    }

    private func read<Value: Sendable>(_ body: @escaping @Sendable (Archive) async throws -> Value) async -> Value? {
        guard let archive = protection.archive else { return nil }
        switch await protection.perform(.archiveRead, { try await body(archive) }) {
        case .success(let value): return value
        case .failure(let error):
            lastError = error.code
            return nil
        }
    }

    // MARK: Exporting

    func export(_ records: [Record], to folder: URL, fallback: [ItemKind: String]) async {
        guard let archive = protection.archive else { return }
        let result = await protection.perform(.archiveExport) { try await Self.write(records, of: archive, to: folder, fallback) }
        if case .failure(let error) = result { lastError = error.code } else { lastError = nil }
    }

    @concurrent
    nonisolated private static func write(_ records: [Record], of archive: Archive, to folder: URL, _ fallback: [ItemKind: String]) async throws {
        var names: ExportNames
        do { names = ExportNames(existing: try FileManager.default.contentsOfDirectory(atPath: folder.path)) } catch { throw CodedError(.exportFailed) }
        for record in records {
            try Task.checkCancellation()
            let data: Data
            if record.kind == .image {
                guard let png = await png(try await archive.picture(of: record.id)) else { throw CodedError(.exportFailed) }
                data = png
            } else { data = Data(try await archive.text(of: record.id).utf8) }
            let file = folder.appending(path: names.next(for: record, fallback: fallback[record.kind] ?? "Item"), directoryHint: .notDirectory)
            do { try data.write(to: file, options: .withoutOverwriting) } catch { throw CodedError(.exportFailed) }
        }
    }

    // MARK: Copying

    /// Several texts are joined by line breaks. Of several pictures each becomes its own item.
    func copy(_ records: [Record]) async -> Bool {
        var items: [NSPasteboardItem] = [], texts: [String] = []
        for record in records {
            if record.kind == .image {
                guard let picture = await picture(of: record.id), let png = await Self.png(picture) else { return false }
                let item = NSPasteboardItem()
                item.setData(png, forType: .png)
                items.append(item)
            } else {
                guard let text = await text(of: record.id) else { return false }
                texts.append(text)
            }
        }
        if !texts.isEmpty {
            let item = NSPasteboardItem()
            item.setString(texts.joined(separator: "\n"), forType: .string)
            items.insert(item, at: 0)
        }
        guard let first = items.first else { return false }
        // Not saved again by this app, and not sent to other devices.
        first.setString("", forType: ClipboardReader.ownMark)
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        return pasteboard.writeObjects(items)
    }

    /// Made at the moment another app takes the picture, so no readable file is ever written.
    @concurrent
    nonisolated static func png(_ picture: RawPicture) async -> Data? {
        let data = NSMutableData()
        do {
            let image = try picture.image()
            guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(destination, image, nil)
            return CGImageDestinationFinalize(destination) ? data as Data : nil
        } catch { return nil }
    }

    /// What the user drags out of a window. Pictures get names that differ from each other.
    func dragged(_ records: [Record], _ text: Translator) -> CardArea.Drag? {
        guard let archive = protection.archive, let first = records.first else { return nil }
        var names = ExportNames()
        let contents = records.map { record in
            DraggedContent(record: record, fileName: names.next(for: record, fallback: text(record.kind.name)), archive: archive, log: protection.log)
        }
        let pictures = contents.filter { $0.record.kind == .image }
        let loaded = pictures.isEmpty ? nil : DraggedContent.loadNow(pictures, within: 0.4)
        let data = Dictionary(uniqueKeysWithValues: zip(pictures.map(\.record.id), loaded ?? []))
        let items = contents.map { (writer: $0.writer(data[$0.record.id]), image: dragImage($0.record)) }
        return CardArea.Drag(ids: Set(records.map(\.id)), kind: first.kind, items: items)
    }

    private func dragImage(_ record: Record) -> NSImage {
        let picture = thumbnails.object(forKey: record.id as NSUUID)
        return NSImage(size: NSSize(width: 110, height: 74), flipped: true) { area in
            let shape = NSBezierPath(roundedRect: area.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            NSColor.windowBackgroundColor.setFill()
            shape.fill()
            NSColor.separatorColor.setStroke()
            shape.stroke()
            let inside = area.insetBy(dx: 7, dy: 7)
            if let picture {
                let scale = min(inside.width / picture.size.width, inside.height / picture.size.height)
                let size = NSSize(width: picture.size.width * scale, height: picture.size.height * scale)
                picture.draw(in: NSRect(x: inside.midX - size.width / 2, y: inside.midY - size.height / 2, width: size.width, height: size.height),
                             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } else if record.kind != .image {
                String(record.excerpt.prefix(120)).draw(in: inside, withAttributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.labelColor])
            }
            return true
        }
    }
}
