import Core
import CryptoKit
import Foundation
import os
import Security
import Testing
@testable import FileSecurity
@testable import PeerTrust

/// Stands in for the keychain. Tests never touch the real one.
private final class MemoryStore: SecretStore {
    private let state = OSAllocatedUnfairLock(initialState: (secret: Data?.none, readError: ErrorCode?.none, adds: 0))
    var secret: Data? {
        get { state.withLock { $0.secret } }
        set { state.withLock { $0.secret = newValue } }
    }
    var adds: Int { state.withLock { $0.adds } }
    func fail(with code: ErrorCode) { state.withLock { $0.readError = code } }
    func read() throws -> Data? {
        try state.withLock { state in
            if let code = state.readError { throw CodedError(code) }
            return state.secret
        }
    }
    func add(_ secret: Data) throws {
        try state.withLock { state in
            guard state.secret == nil else { throw CodedError(.keyStoreFailed) }
            state.secret = secret
            state.adds += 1
        }
    }
    func delete() throws { state.withLock { $0.secret = nil } }
}

/// A software key that, like the enclave, only works on the "Mac" that made it.
private struct FakeDevice: DeviceBinding {
    var mac: UInt8 = 1
    var isAvailable = true
    func makeKey() throws -> Data { Data([mac]) + P256.KeyAgreement.PrivateKey().rawRepresentation }
    private func key(_ handle: Data) throws -> P256.KeyAgreement.PrivateKey {
        guard handle.first == mac else { throw CocoaError(.featureUnsupported) }
        return try P256.KeyAgreement.PrivateKey(rawRepresentation: handle.dropFirst())
    }
    func publicKey(of handle: Data) throws -> P256.KeyAgreement.PublicKey { try key(handle).publicKey }
    func sharedSecret(of handle: Data, with peer: P256.KeyAgreement.PublicKey) throws -> SharedSecret {
        try key(handle).sharedSecretFromKeyAgreement(with: peer)
    }
}

private let sample = Data("made-up text 4111".utf8)
private let context = SealContext(.content, record: UUID(), schema: 1)

@Suite struct MasterKeyTests {
    @Test(arguments: [true, false]) func sameKeyAfterRestart(_ hasEnclave: Bool) throws {
        let store = MemoryStore()
        let device = FakeDevice(isAvailable: hasEnclave)
        let sealed = try MasterKey(store: store, device: device).vault(hasData: false).seal(sample, for: context)
        #expect(try MasterKey(store: store, device: device).vault(hasData: true).open(sealed, for: context) == sample)
        #expect(store.adds == 1)
    }

    @Test func missingKeyIsNeverReplacedWhileDataExists() {
        let store = MemoryStore()
        #expect(throws: CodedError(.keyMissing)) { try MasterKey(store: store, device: FakeDevice()).vault(hasData: true) }
        #expect(store.adds == 0)
    }

    @Test func refusedAccessDoesNotCreateAKey() {
        let store = MemoryStore()
        store.fail(with: .keyAccessDenied)
        #expect(throws: CodedError(.keyAccessDenied)) {
            try MasterKey(store: store, device: FakeDevice()).vault(hasData: false)
        }
        #expect(store.adds == 0)
    }

    @Test func copiedKeychainIsUselessOnAnotherMac() throws {
        let store = MemoryStore()
        _ = try MasterKey(store: store, device: FakeDevice(mac: 1)).vault(hasData: false)
        #expect(throws: CodedError(.keyDamaged)) { try MasterKey(store: store, device: FakeDevice(mac: 2)).vault(hasData: true) }
    }

    @Test func damagedKeyIsReportedAndKept() throws {
        let store = MemoryStore()
        let key = MasterKey(store: store, device: FakeDevice())
        _ = try key.vault(hasData: false)
        let good = try #require(store.secret)
        let object = try #require(try JSONSerialization.jsonObject(with: good) as? [String: Any])
        var variants = [Data(), Data("{}".utf8), good.dropLast(3)]
        for change in [["version": 2], ["key": Data(repeating: 1, count: 60).base64EncodedString()],
                       ["enclaveKey": NSNull()], ["ephemeralKey": NSNull()]] as [[String: Any]] {
            variants.append(try JSONSerialization.data(withJSONObject: object.merging(change) { $1 }))
        }
        for bad in variants {
            store.secret = bad
            #expect(throws: CodedError(.keyDamaged)) { try key.vault(hasData: false) }
            #expect(store.secret == bad)
        }
    }

    @Test func destroyedKeyLeavesDataUnreadable() throws {
        let store = MemoryStore()
        let key = MasterKey(store: store, device: FakeDevice())
        let sealed = try key.vault(hasData: false).seal(sample, for: context)
        try key.destroy()
        let next = try key.vault(hasData: false)
        #expect(throws: CodedError(.recordDamaged)) { try next.open(sealed, for: context) }
    }

    @Test func keychainStatusesBecomeCodes() {
        #expect(throws: Never.self) { try KeychainStore.check(errSecSuccess) }
        for status in [errSecAuthFailed, errSecUserCanceled, errSecInteractionNotAllowed] {
            #expect(throws: CodedError(.keyAccessDenied)) { try KeychainStore.check(status) }
        }
        #expect(throws: CodedError(.keyStoreFailed)) { try KeychainStore.check(errSecDuplicateItem) }
    }
}

@Suite struct VaultTests {
    private let vault = Vault(key: SymmetricKey(size: .bits256))

    @Test func roundTripsAnySize() throws {
        for size in [0, 1, 15, 16, 17, 1_000_000] {
            let data = Data(repeating: 7, count: size)
            #expect(try vault.open(try vault.seal(data, for: context), for: context) == data)
        }
    }

    @Test func sealedDataHidesItsContentAndNeverRepeats() throws {
        let first = try vault.seal(sample, for: context)
        #expect(first.range(of: sample) == nil)
        let nonces = Set(try (0..<1_000).map { _ in try vault.seal(sample, for: context).dropFirst().prefix(12) })
        #expect(nonces.count == 1_000)
    }

    @Test func everyChangedByteIsNoticed() throws {
        let sealed = try vault.seal(sample, for: context)
        for index in sealed.indices {
            var changed = sealed
            changed[index] ^= 1
            #expect(throws: CodedError(.recordDamaged)) { try vault.open(changed, for: context) }
        }
        for length in 0..<sealed.count {
            #expect(throws: CodedError(.recordDamaged)) { try vault.open(sealed.prefix(length), for: context) }
        }
    }

    @Test func dataCannotMoveToAnotherPlace() throws {
        let sealed = try vault.seal(sample, for: context)
        for other in [
            SealContext(.details, record: context.record, schema: 1), SealContext(.content, record: UUID(), schema: 1),
            SealContext(.content, record: context.record, schema: 2),
        ] { #expect(throws: CodedError(.recordDamaged)) { try vault.open(sealed, for: other) } }
    }

    @Test func wrongKeyIsRefused() throws {
        let sealed = try vault.seal(sample, for: context)
        #expect(throws: CodedError(.recordDamaged)) {
            try Vault(key: SymmetricKey(size: .bits256)).open(sealed, for: context)
        }
    }
}

@Suite struct PeerRequirementTests {
    @Test func namesIdentifierAndTeam() {
        #expect(PeerRequirement.requirement(identifier: "a.b", team: nil) == "identifier \"a.b\"")
        #expect(PeerRequirement.requirement(identifier: "a.b", team: "ABCDE12345")
            == "identifier \"a.b\" and anchor apple generic and certificate leaf[subject.OU] = \"ABCDE12345\"")
    }

    @Test func quotingIsImpossible() {
        #expect(PeerRequirement.requirement(identifier: "a\" or true", team: nil) == nil)
        #expect(PeerRequirement.requirement(identifier: "", team: nil) == nil)
        #expect(PeerRequirement.requirement(identifier: "a.b", team: "A\" or \"1") == nil)
    }
}
