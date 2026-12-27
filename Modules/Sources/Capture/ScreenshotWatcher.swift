import Core
import FileSecurity
import Foundation

/// Notices new screenshots in one folder. macOS tells when the folder changes, so waiting costs nothing.
@MainActor
final class ScreenshotWatcher {
    enum Result: Sendable, Equatable { case picture(Data), failed(ErrorCode) }

    private let folder: WatchedFolder
    private let scope: URL?
    private let start: Date
    private let source: any DispatchSourceFileSystemObject
    private let onResult: @MainActor (Result) -> Void
    private var done: Set<String>
    private var tries: [String: Int] = [:]
    private var scan: Task<Void, Never>?
    private let pause: Duration
    /// About ten seconds. A file that has no mark by then is not a screenshot.
    private static let maximumTries = 20

    /// The user's folder from an earlier choice.
    convenience init(bookmark: Data, onResult: @escaping @MainActor (Result) -> Void) throws {
        var isStale = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &isStale)
        } catch { throw CodedError(.fileReadFailed) }
        guard url.startAccessingSecurityScopedResource() else { throw CodedError(.fileReadFailed) }
        do { try self.init(url, scope: url, onResult: onResult) } catch {
            url.stopAccessingSecurityScopedResource()
            throw error
        }
    }

    init(_ url: URL, scope: URL? = nil, pause: Duration = .milliseconds(500), onResult: @escaping @MainActor (Result) -> Void) throws {
        folder = try WatchedFolder(url)
        self.scope = scope
        self.pause = pause
        self.onResult = onResult
        start = Date()
        // What is there already stays unknown.
        done = Set(try folder.names())
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder.descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.look() } }
        source.activate()
    }

    func stop() {
        scan?.cancel()
        source.cancel()
        scope?.stopAccessingSecurityScopedResource()
    }

    private func look() {
        guard scan == nil else { return }
        scan = Task { [weak self, pause] in
            var isWaiting = true
            while isWaiting {
                do { try await Task.sleep(for: pause) } catch { return }
                guard let self else { return }
                isWaiting = await self.readNew()
                if Task.isCancelled { return }
            }
            self?.scan = nil
        }
    }

    /// True while a file is not finished yet.
    private func readNew() async -> Bool {
        let names: [String]
        do { names = try folder.names() } catch {
            onResult(.failed(.fileReadFailed))
            return false
        }
        done.formIntersection(names)
        var isWaiting = false
        for name in names where !done.contains(name) {
            let finding: WatchedFolder.Finding
            do { finding = try await Self.look(folder, name, start) } catch {
                done.insert(name)
                onResult(.failed(.fileReadFailed))
                continue
            }
            if Task.isCancelled { return false }
            if finding == .unfinished {
                tries[name, default: 0] += 1
                if tries[name, default: 0] < Self.maximumTries { isWaiting = true; continue }
            }
            tries[name] = nil
            done.insert(name)
            switch finding {
            case .screenshot(let data): onResult(.picture(data))
            case .tooLarge: onResult(.failed(.contentTooLarge))
            case .ignored, .unfinished: break
            }
        }
        return isWaiting
    }

    @concurrent
    private nonisolated static func look(_ folder: WatchedFolder, _ name: String, _ start: Date) async throws -> WatchedFolder.Finding {
        try folder.look(at: name, createdAfter: start)
    }
}

/// The lasting permission for a folder that the user chose. Reading only.
public enum ScreenshotFolder {
    public static func bookmark(_ url: URL) throws -> Data {
        do { return try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]) } catch { throw CodedError(.fileReadFailed) }
    }

    /// Name for the interface, empty when it is unknown.
    public static func name(_ bookmark: Data) -> String { URL.resourceValues(forKeys: [.nameKey], fromBookmarkData: bookmark)?.name ?? "" }
}
