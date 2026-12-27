import Core
import Foundation

/// One small encrypted file. Written completely or not at all, readable only by this user.
public struct SealedFile: Sendable {
    private let url: URL
    private let context: SealContext

    public init(url: URL, context: SealContext) {
        self.url = url
        self.context = context
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Nil when the file does not exist.
    public func read(with vault: Vault) throws -> Data? {
        guard exists else { return nil }
        let sealed: Data
        do { sealed = try Data(contentsOf: url) } catch { throw CodedError(.fileReadFailed) }
        return try vault.open(sealed, for: context)
    }

    public func delete() throws {
        guard exists else { return }
        do { try FileManager.default.removeItem(at: url) } catch { throw CodedError(.fileWriteFailed) }
    }

    public func write(_ data: Data, with vault: Vault) throws {
        let sealed = try vault.seal(data, for: context)
        do {
            try PrivateFolder.create(url.deletingLastPathComponent())
            try sealed.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { throw CodedError(.fileWriteFailed) }
    }
}

/// Folder that only this user can open.
public enum PrivateFolder {
    public static func create(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        } catch { throw CodedError(.fileWriteFailed) }
    }
}
