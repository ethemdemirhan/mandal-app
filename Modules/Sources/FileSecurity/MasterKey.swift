import Core
import CryptoKit
import Foundation

/// Creates, loads and destroys the master key.
///
/// With a Secure Enclave the keychain holds the key only in wrapped form, so a copied keychain
/// is useless on another Mac. Without one the key itself is in the keychain.
public struct MasterKey: Sendable {
    private struct Stored: Codable {
        var version = 1
        /// Set together: the enclave key and the public key that wrapped the master key.
        var enclaveKey: Data?
        var ephemeralKey: Data?
        /// The wrapped master key, or the plain one when there is no enclave.
        var key: Data
    }

    private let store: any SecretStore
    private let device: any DeviceBinding

    public init(store: any SecretStore, device: any DeviceBinding = SecureEnclaveBinding()) {
        self.store = store
        self.device = device
    }

    /// `hasData` says whether encrypted data exists. A new key would make that data unreadable for good,
    /// so a missing key is then an error and not a reason to create one.
    public func vault(hasData: Bool) throws -> Vault {
        if let stored = try store.read() { return Vault(key: try unwrap(stored)) }
        guard !hasData else { throw CodedError(.keyMissing) }
        try store.add(try wrap(SymmetricKey(size: .bits256)))
        // Read back, so data is only ever sealed with a key that can be loaded again.
        guard let stored = try store.read() else { throw CodedError(.keyStoreFailed) }
        return Vault(key: try unwrap(stored))
    }

    /// After this everything sealed with the key is unreadable.
    public func destroy() throws { try store.delete() }

    private func wrap(_ key: SymmetricKey) throws -> Data {
        do {
            let plain = key.withUnsafeBytes { Data($0) }
            guard device.isAvailable else { return try JSONEncoder().encode(Stored(key: plain)) }
            let handle = try device.makeKey()
            let ephemeral = P256.KeyAgreement.PrivateKey()
            let secret = try ephemeral.sharedSecretFromKeyAgreement(with: try device.publicKey(of: handle))
            let ephemeralKey = ephemeral.publicKey.x963Representation
            let box = try AES.GCM.seal(plain, using: Self.wrappingKey(secret, ephemeralKey))
            guard let sealed = box.combined else { throw CodedError(.keyStoreFailed) }
            return try JSONEncoder().encode(Stored(enclaveKey: handle, ephemeralKey: ephemeralKey, key: sealed))
        } catch { throw CodedError(.keyStoreFailed) }
    }

    private func unwrap(_ data: Data) throws -> SymmetricKey {
        do {
            let stored = try JSONDecoder().decode(Stored.self, from: data)
            guard stored.version == 1 else { throw CodedError(.keyDamaged) }
            var plain = stored.key
            switch (stored.enclaveKey, stored.ephemeralKey) {
            case (nil, nil): break
            case (let handle?, let ephemeralKey?):
                let peer = try P256.KeyAgreement.PublicKey(x963Representation: ephemeralKey)
                let secret = try device.sharedSecret(of: handle, with: peer)
                plain = try AES.GCM.open(
                    try AES.GCM.SealedBox(combined: stored.key), using: Self.wrappingKey(secret, ephemeralKey))
            default: throw CodedError(.keyDamaged)
            }
            guard plain.count == 32 else { throw CodedError(.keyDamaged) }
            return SymmetricKey(data: plain)
        } catch { throw CodedError(.keyDamaged) }
    }

    private static func wrappingKey(_ secret: SharedSecret, _ ephemeralKey: Data) -> SymmetricKey {
        secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data("master-key-wrap/1".utf8) + ephemeralKey, outputByteCount: 32)
    }
}
