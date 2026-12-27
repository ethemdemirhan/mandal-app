import AppKit
import Core
import Foundation
import Observability
import os
import Storage

/// Hands the content of a card to the app it is dropped on.
struct DraggedContent: Sendable {
    let record: Record
    /// For a picture that is dropped on a folder.
    let fileName: String
    let archive: Archive
    let log: EventLog

    /// `picture` is the PNG, if it could be read in time.
    func writer(_ picture: Data?) -> any NSPasteboardWriting {
        if record.kind == .image { return DraggedPicture(self, picture) }
        let item = NSPasteboardItem()
        // The excerpt is the whole text, unless the text is very long.
        if record.isExcerptComplete { item.setString(record.excerpt, forType: .string) } else { item.setDataProvider(DraggedText(self), forTypes: [.string]) }
        return item
    }

    @concurrent
    func load() async throws -> Data {
        guard record.kind == .image else { return Data(try await archive.text(of: record.id).utf8) }
        guard let png = await LibraryModel.png(try await archive.picture(of: record.id)) else { throw CodedError(.exportFailed) }
        return png
    }

    /// AppKit wants the answer at once. The work needs no main thread, so waiting for it here cannot block it.
    /// Nil when it takes longer than `limit`. All or nothing: a part of the pictures would look like all of them.
    static func loadNow(_ contents: [DraggedContent], within limit: TimeInterval) -> [Data]? {
        guard let log = contents.first?.log else { return nil }
        let result = OSAllocatedUnfairLock<[Data]?>(initialState: nil), done = DispatchSemaphore(value: 0)
        let work = Task.detached(priority: .userInitiated) {
            let loaded = await ProtectionModel.perform(.archiveRead, log) {
                try await withThrowingTaskGroup(of: (Int, Data).self) { group in
                    for (index, content) in contents.enumerated() { group.addTask { (index, try await content.load()) } }
                    var all = [Data](repeating: Data(), count: contents.count)
                    for try await (index, data) in group { all[index] = data }
                    try Task.checkCancellation()
                    return all
                }
            }
            if case .success(let data) = loaded { result.withLock { $0 = data } }
            done.signal()
        }
        guard done.wait(timeout: .now() + limit) == .success else {
            work.cancel()
            return nil
        }
        return result.withLock { $0 }
    }

    /// The other app chose this place. An existing file is never replaced.
    func write(to url: URL) async throws {
        try await ProtectionModel.perform(.archiveExport, log) {
            let data = try await load()
            do { try data.write(to: url, options: .withoutOverwriting) } catch { throw CodedError(.exportFailed) }
        }.get()
    }
}

/// A file for Finder, and the picture itself for apps that take pictures.
final class DraggedPicture: NSFilePromiseProvider, NSFilePromiseProviderDelegate {
    private var content: DraggedContent?
    private var picture: Data?

    convenience init(_ content: DraggedContent, _ picture: Data?) {
        self.init()
        self.content = content
        self.picture = picture
        fileType = "public.png"
        delegate = self
    }

    // Next to a promised file macOS never asks for data that is only promised, so the picture must be there from the start.
    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + (picture == nil ? [] : [.png])
    }

    override func writingOptions(forType type: NSPasteboard.PasteboardType, pasteboard: NSPasteboard) -> NSPasteboard.WritingOptions {
        type == .png ? [] : super.writingOptions(forType: type, pasteboard: pasteboard)
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        type == .png ? picture : super.pasteboardPropertyList(forType: type)
    }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType fileType: String) -> String { content?.fileName ?? "Item.png" }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping ((any Error)?) -> Void) {
        // Swift 6.4 crashes on the async form of this method.
        let finish = UncheckedFinish(call: completionHandler)
        guard let content else { return finish.call(CodedError(.recordMissing)) }
        Task {
            do {
                try await content.write(to: url)
                finish.call(nil)
            } catch { finish.call(error) }
        }
    }

    /// AppKit's callback may be called from any thread but is not marked so.
    private struct UncheckedFinish: @unchecked Sendable { let call: ((any Error)?) -> Void }
}

private final class DraggedText: NSObject, NSPasteboardItemDataProvider {
    private let content: DraggedContent
    init(_ content: DraggedContent) { self.content = content }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        if let data = DraggedContent.loadNow([content], within: 10)?.first { item.setData(data, forType: type) }
    }
}
