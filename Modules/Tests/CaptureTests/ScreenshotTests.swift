import Core
import Darwin
import Foundation
import Testing
@testable import Capture
@testable import FileSecurity

private struct Folder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "screenshots-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    func write(_ name: String, _ text: String = "picture", isMarked: Bool = true) throws {
        let file = url.appending(path: name)
        try Data(text.utf8).write(to: file)
        if isMarked { try mark(name) }
    }

    func mark(_ name: String) throws { #expect(setxattr(url.appending(path: name).path, WatchedFolder.mark, "1", 1, 0, 0) == 0) }
    func remove() throws { try FileManager.default.removeItem(at: url) }
}

@Suite struct WatchedFolderTests {
    @Test func onlyNewMarkedPlainFilesAreRead() throws {
        let folder = try Folder(), watched = try WatchedFolder(folder.url), start = Date(timeIntervalSinceNow: -60)
        try folder.write("good.png")
        try folder.write("other.png", isMarked: false)
        try folder.write(".hidden.png")
        try folder.write("empty.png", "")
        let outside = folder.url.appending(path: "good.png").path
        #expect(symlink(outside, folder.url.appending(path: "link.png").path) == 0)
        #expect(mkfifo(folder.url.appending(path: "pipe.png").path, 0o600) == 0)
        try FileManager.default.createDirectory(at: folder.url.appending(path: "folder.png"), withIntermediateDirectories: false)
        #expect(try !watched.names().contains(".hidden.png"))
        #expect(try watched.look(at: "good.png", createdAfter: start) == .screenshot(Data("picture".utf8)))
        #expect(try watched.look(at: "good.png", createdAfter: Date(timeIntervalSinceNow: 60)) == .ignored)
        for name in ["other.png", "empty.png"] { #expect(try watched.look(at: name, createdAfter: start) == .unfinished) }
        for name in ["link.png", "pipe.png", "folder.png", "missing.png", "../\(folder.url.lastPathComponent)/good.png"] {
            #expect(try watched.look(at: name, createdAfter: start) == .ignored)
        }
        try folder.remove()
    }

    @Test func hugeFilesAreNotRead() throws {
        let folder = try Folder(), watched = try WatchedFolder(folder.url)
        try folder.write("huge.png")
        #expect(truncate(folder.url.appending(path: "huge.png").path, off_t(Limits.imageBytes + 1)) == 0)
        #expect(try watched.look(at: "huge.png", createdAfter: .distantPast) == .tooLarge)
        try folder.remove()
    }

    @Test func aFolderThatIsGoneIsAnError() throws {
        let folder = try Folder()
        try folder.remove()
        #expect(throws: CodedError(.fileReadFailed)) { try WatchedFolder(folder.url) }
    }
}

@MainActor
@Suite struct ScreenshotWatcherTests {
    @Test func reportsEachNewScreenshotOnce() async throws {
        let folder = try Folder()
        try folder.write("old.png", "old")
        var results: [ScreenshotWatcher.Result] = []
        let watcher = try ScreenshotWatcher(folder.url, pause: .milliseconds(20)) { results.append($0) }
        func wait(_ count: Int) async throws { for _ in 0..<200 where results.count < count { try await Task.sleep(for: .milliseconds(10)) } }
        try folder.write("a.png", "a")
        try await wait(1)
        try folder.write("private photo.png", "photo", isMarked: false)
        // The mark arrives later than the file.
        try folder.write("b.png", "b", isMarked: false)
        try await Task.sleep(for: .milliseconds(60))
        try folder.mark("b.png")
        try await wait(2)
        try FileManager.default.moveItem(at: folder.url.appending(path: "old.png"), to: folder.url.appending(path: "renamed.png"))
        try await Task.sleep(for: .milliseconds(200))
        #expect(results == [.picture(Data("a".utf8)), .picture(Data("b".utf8))])
        watcher.stop()
        try folder.write("c.png", "c")
        try await Task.sleep(for: .milliseconds(150))
        #expect(results.count == 2)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).count == 5)
        try folder.remove()
    }
}
