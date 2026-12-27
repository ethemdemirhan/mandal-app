import Core
import Foundation
import Security

/// Holds one small secret.
public protocol SecretStore: Sendable {
    /// Nil when nothing is stored. Any other problem is an error, never nil.
    func read() throws -> Data?
    /// Fails when a secret already exists, so an existing key is never replaced.
    func add(_ secret: Data) throws
    func delete() throws
}

/// The login keychain of this Mac. The data protection keychain would need a provisioning profile.
public struct KeychainStore: SecretStore {
    private let service: String
    private let account: String

    public init(service: String, account: String) {
        self.service = service
        self.account = account
    }

    private var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
         kSecAttrSynchronizable: false]
    }

    public func read() throws -> Data? {
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try Self.check(status)
        guard let data = result as? Data else { throw CodedError(.keyStoreFailed) }
        return data
    }

    public func add(_ secret: Data) throws {
        var attributes = item
        attributes[kSecValueData] = secret
        try Self.check(SecItemAdd(attributes as CFDictionary, nil))
    }

    public func delete() throws {
        let status = SecItemDelete(item as CFDictionary)
        if status != errSecItemNotFound { try Self.check(status) }
    }

    static func check(_ status: OSStatus) throws {
        switch status {
        case errSecSuccess: return
        case errSecAuthFailed, errSecUserCanceled, errSecInteractionNotAllowed, errSecInteractionRequired:
            throw CodedError(.keyAccessDenied)
        default: throw CodedError(.keyStoreFailed)
        }
    }
}
