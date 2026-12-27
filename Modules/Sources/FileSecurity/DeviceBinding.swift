import CryptoKit
import Foundation

/// A private key that only this Mac can use. `handle` is not secret on its own.
public protocol DeviceBinding: Sendable {
    var isAvailable: Bool { get }
    func makeKey() throws -> Data
    func publicKey(of handle: Data) throws -> P256.KeyAgreement.PublicKey
    func sharedSecret(of handle: Data, with peer: P256.KeyAgreement.PublicKey) throws -> SharedSecret
}

public struct SecureEnclaveBinding: DeviceBinding {
    public init() {}

    public var isAvailable: Bool { SecureEnclave.isAvailable }
    public func makeKey() throws -> Data { try SecureEnclave.P256.KeyAgreement.PrivateKey().dataRepresentation }

    public func publicKey(of handle: Data) throws -> P256.KeyAgreement.PublicKey {
        try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle).publicKey
    }

    public func sharedSecret(of handle: Data, with peer: P256.KeyAgreement.PublicKey) throws -> SharedSecret {
        try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle).sharedSecretFromKeyAgreement(with: peer)
    }
}
