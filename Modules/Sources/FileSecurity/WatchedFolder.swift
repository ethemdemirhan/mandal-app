import Core
import Darwin
import Foundation

/// A folder the user chose. Reads new screenshots from it and never follows links or changes a file.
public final class WatchedFolder: Sendable {
    public enum Finding: Sendable, Equatable {
        /// Still being written. Ask again later.
        case unfinished
        /// Not a new screenshot, or not a plain file of this user.
        case ignored
        case tooLarge
        case screenshot(Data)
    }

    /// macOS puts this mark on every screenshot it takes, so other pictures in the folder stay private.
    static let mark = "com.apple.metadata:kMDItemIsScreenCapture"

    public let descriptor: Int32
    private let path: String

    public init(_ url: URL) throws {
        path = url.path
        descriptor = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw CodedError(.fileReadFailed) }
    }

    deinit { close(descriptor) }

    /// Hidden files are left out: macOS uses such names while it is writing.
    public func names() throws -> [String] {
        do { return try FileManager.default.contentsOfDirectory(atPath: path).filter { !$0.hasPrefix(".") } } catch { throw CodedError(.fileReadFailed) }
    }

    /// Opens the file once and checks what was opened, so it cannot be exchanged between check and use.
    public func look(at name: String, createdAfter start: Date) throws -> Finding {
        guard !name.contains("/") else { return .ignored }
        let file = openat(descriptor, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard file >= 0 else { return .ignored }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        var before = stat(), after = stat()
        guard fstat(file, &before) == 0, before.st_mode & S_IFMT == S_IFREG, before.st_uid == getuid() else { return .ignored }
        let created = Double(before.st_birthtimespec.tv_sec) + Double(before.st_birthtimespec.tv_nsec) / 1e9
        guard created >= start.timeIntervalSince1970 else { return .ignored }
        // The mark can arrive a moment after the file.
        guard fgetxattr(file, Self.mark, nil, 0, 0, 0) > 0 else { return .unfinished }
        guard before.st_size <= Limits.imageBytes else { return .tooLarge }
        let data: Data
        do { data = try handle.read(upToCount: Limits.imageBytes + 1) ?? Data() } catch { throw CodedError(.fileReadFailed) }
        guard fstat(file, &after) == 0, !data.isEmpty, data.count == Int(after.st_size), before.st_size == after.st_size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec, before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec else {
            return .unfinished
        }
        return .screenshot(data)
    }
}
