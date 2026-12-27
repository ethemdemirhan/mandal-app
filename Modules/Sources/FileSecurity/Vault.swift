import Core
import CryptoKit
import Foundation

/// Where a piece of data belongs. It is authenticated, so sealed data cannot be moved to another place unnoticed.
public struct SealContext: Hashable, Sendable {
    /// Each purpose has its own key. Raw values are part of the file format and must never change.
    public enum Purpose: String, Sendable, CaseIterable { case content, details, thumbnail, settings }

    public let purpose: Purpose
    public let record: UUID
    public let schema: UInt32

    public init(_ purpose: Purpose, record: UUID, schema: UInt32) {
        self.purpose = purpose
        self.record = record
        self.schema = schema
    }

    fileprivate var authenticated: Data {
        var data = Data("\(purpose.rawValue)/".utf8)
        withUnsafeBytes(of: record.uuid) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: schema.bigEndian) { data.append(contentsOf: $0) }
        return data
    }
}

/// Seals and opens data with AES-GCM. CryptoKit chooses a new random nonce for every seal.
public struct Vault: Sendable {
    private static let version: UInt8 = 1
    private let keys: [SealContext.Purpose: SymmetricKey]

    init(key: SymmetricKey) {
        keys = Dictionary(uniqueKeysWithValues: SealContext.Purpose.allCases.map { purpose in
            (purpose, HKDF<SHA256>.deriveKey(
                inputKeyMaterial: key, info: Data("vault/1/\(purpose.rawValue)".utf8), outputByteCount: 32))
        })
    }

    /// One version byte, then nonce, ciphertext and tag.
    public func seal(_ data: Data, for context: SealContext) throws -> Data {
        guard let key = keys[context.purpose] else { throw CodedError(.recordSealFailed) }
        do {
            guard let sealed = try AES.GCM.seal(data, using: key, authenticating: context.authenticated).combined
            else { throw CodedError(.recordSealFailed) }
            return Data([Self.version]) + sealed
        } catch { throw CodedError(.recordSealFailed) }
    }

    public func open(_ sealed: Data, for context: SealContext) throws -> Data {
        guard let key = keys[context.purpose], sealed.first == Self.version else { throw CodedError(.recordDamaged) }
        do {
            return try AES.GCM.open(
                try AES.GCM.SealedBox(combined: sealed.dropFirst()), using: key, authenticating: context.authenticated)
        } catch { throw CodedError(.recordDamaged) }
    }
}

extension Vault {
    /// A vault whose key exists only in memory. For tests and trials: nothing sealed with it can be opened later.
    public static func temporary() -> Vault { Vault(key: SymmetricKey(size: .bits256)) }
}
