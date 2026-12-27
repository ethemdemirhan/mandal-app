import Core
import Foundation
import Testing
@testable import FileSecurity

// Every number here is made up or a published example. Tokens are put together at run time, so no file contains one.

private func scan(_ text: String, _ kinds: Set<SensitiveKind> = Set(SensitiveKind.builtIn)) throws -> SensitiveKind? {
    try SensitiveScanner(kinds: kinds).find(in: text)
}

/// Adds the digit that makes the number pass the card check.
private func card(_ prefix: String, length: Int) -> String {
    let body = prefix + String(repeating: "7", count: length - 1 - prefix.count)
    for digit in 0...9 where SensitiveScanner.passesLuhn((body + "\(digit)").compactMap { $0.wholeNumberValue.map(UInt8.init) }) {
        return body + "\(digit)"
    }
    return body
}

private let letters = String(repeating: "aB3dE6gH9k", count: 6)

@Suite struct NumberTests {
    @Test(arguments: [
        "4111111111111111", "4111 1111 1111 1111", "4111-1111-1111-1111", "4111.1111.1111.1111", "my card: 4111 1111 1111 1111 thanks",
        "4111 1111 1111 1111 12/27 123", "no 42, 4111 1111 1111 1111", "4111\n1111\n1111\n1111", "4111 - 1111 1111 1111",
        "４１１１１１１１１１１１１１１１", "٤١١١١١١١١١١١١١١١", "4111\u{200B}1111\u{200B}1111\u{200B}1111", "4111\u{A0}1111\u{2009}1111\u{2011}1111",
        "x4111111111111111x", "{\"pan\":\"4111111111111111\"}",
    ])
    func findsCards(_ text: String) throws { #expect(try scan(text) == .card) }

    @Test(arguments: [("4", 13), ("4", 16), ("4", 19), ("51", 16), ("55", 16), ("2221", 16), ("2720", 16), ("9792", 16),
                      ("34", 15), ("37", 15), ("36", 14), ("3528", 16), ("6011", 16), ("65", 16), ("62", 17), ("6759", 13)])
    func findsEveryNetwork(_ prefix: String, _ length: Int) throws {
        #expect(try scan(card(prefix, length: length)) == .card)
    }

    @Test(arguments: [
        "4111111111111112", "4111 1111 1111 111", "1234567812345670", "2026-12-27 10:30:00", "+90 555 000 00 00", "0000000000000000",
        "41111111111111111111111111111111", "4111 1111     1111 1111", "4111a1111b1111c1111", "",
    ])
    func ignoresOtherNumbers(_ text: String) throws { #expect(try scan(text) == nil) }

    @Test(arguments: [
        "TR330006100519786457841326", "TR33 0006 1005 1978 6457 8413 26", "tr33-0006-1005-1978-6457-8413-26",
        "IBAN: TR330006100519786457841326.", "GB82 WEST 1234 5698 7654 32", "DE89370400440532013000", "NO9386011117947",
        "(TR33\u{A0}0006\u{A0}1005\u{A0}1978\u{A0}6457\u{A0}8413\u{A0}26)",
    ])
    func findsIBANs(_ text: String) throws { #expect(try scan(text) == .iban) }

    @Test(arguments: [
        "TR330006100519786457841327", "TR33000610051978645784132", "TR3300061005197864578413260", "XX330006100519786457841326",
        "ATR330006100519786457841326", "TRUE is a word with more letters after it",
    ])
    func ignoresWrongIBANs(_ text: String) throws { #expect(try scan(text, [.iban]) == nil) }

    @Test(arguments: ["10000000146", "TCKN 10000000146.", "100 000 001 46", "100-000-001-46", "10000000146 10", "١٠٠٠٠٠٠٠١٤٦"])
    func findsTCKNs(_ text: String) throws { #expect(try scan(text) == .tckn) }

    @Test(arguments: ["10000000147", "10000000156", "00000000000", "1000000014", "100000001460", "05550000000", "12345678901"])
    func ignoresOtherElevenDigits(_ text: String) throws { #expect(try scan(text) == nil) }
}

@Suite struct TokenTests {
    private func jwt(_ header: String) -> String {
        func part(_ text: String) -> String {
            Data(text.utf8).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        }
        return "\(part(header)).\(part("{\"sub\":\"nobody\"}")).c2lnbmF0dXJl"
    }

    @Test func findsJWTs() throws {
        let token = jwt("{\"alg\":\"HS256\",\"typ\":\"JWT\"}")
        for text in [token, "cookie=\(token);", "a.b.\(token)", jwt("{\"alg\":\"none\"}")] { #expect(try scan(text) == .jwt) }
        for text in [jwt("{\"typ\":\"JWT\"}"), jwt("not json"), "example.module.function.name.that.is.long", "1.2.3"] {
            #expect(try scan(text) == nil)
        }
    }

    @Test func findsPrivateKeys() throws {
        for name in ["", "RSA ", "EC ", "OPENSSH ", "ENCRYPTED ", "DSA "] {
            #expect(try scan("text\n-----BEGIN \(name)PRIVATE" + " KEY-----\nMIIE") == .privateKey)
        }
        #expect(try scan("-----BEGIN PGP PRIVATE" + " KEY BLOCK-----") == .privateKey)
        #expect(try scan("PuTTY-User-Key" + "-File-3: ssh-ed25519") == .privateKey)
        #expect(try scan("-----BEGIN PUBLIC KEY-----\nMIIB") == nil)
        #expect(try scan("-----BEGIN CERTIFICATE-----\nMIIB") == nil)
    }

    @Test(arguments: ["sk-", "sk-proj-", "sk_live_", "ghp_", "github_pat_", "glpat-", "xoxb-", "AKIA", "AIza", "npm_", "hf_", "SG."])
    func findsKnownPrefixes(_ prefix: String) throws {
        for text in [prefix + letters, "KEY=\"\(prefix)\(letters)\"", "export A=\(prefix)\(letters)\n"] {
            #expect(try scan(text) == .apiToken)
        }
        #expect(try scan("the prefix \(prefix) alone") == nil)
        #expect(try scan("a" + prefix + letters) == nil)
    }

    @Test func findsAuthorizationHeaders() throws {
        for text in ["Authorization: Bearer \(letters)", "authorization: basic YTpiYzEyMw==", "curl -H 'Authorization: token \(letters)'",
                     "{\"Authorization\": \"Bearer \(letters)\"}", "bearer \(letters)"] { #expect(try scan(text) == .apiToken) }
        for text in ["The bearer of good news", "Authorization is needed", "authorization: none", "Authorization: yes"] {
            #expect(try scan(text) == nil)
        }
    }

    @Test(arguments: [
        "https://user:pass@example.com/", "https://name@example.com", "postgres://app:pw123@db.example/x", "https://example.com/?token=abc",
        "https://example.com/cb?state=1&code=xyz", "https://example.com/#access_token=abc", "see https://example.com/?a=1&amp;client_secret=q",
        "https://example.com/?X-Amz-Signature=00ff", "https://example.com/?ToKeN=abc", "https://example.com/?%74oken=abc",
    ])
    func findsSecretsInLinks(_ text: String) throws { #expect(try scan(text) == .linkSecret) }

    @Test(arguments: [
        "https://example.com/path?q=token&page=2", "https://example.com/?token=", "ssh://git@example.com/repo", "https://example.com/@name",
        "https://example.com/?postcode=34000", "name@example.com", "https://example.com/a?b=user@example.com", "12:30 @ office",
    ])
    func ignoresOrdinaryLinks(_ text: String) throws { #expect(try scan(text) == nil) }
}

@Suite struct ScannerSettingsTests {
    @Test func eachKindCanBeSwitchedOff() throws {
        let samples: [SensitiveKind: String] = [
            .card: "4111111111111111", .iban: "TR330006100519786457841326", .tckn: "10000000146", .linkSecret: "https://a.example/?token=x",
            .apiToken: "Bearer \(letters)", .privateKey: "BEGIN PRIVATE" + " KEY", .jwt: "eyJhbGciOiJub25lIn0.e30.",
        ]
        #expect(Set(samples.keys) == Set(SensitiveKind.builtIn))
        for (kind, text) in samples {
            #expect(try scan(text, [kind]) == kind)
            #expect(try scan(text, Set(SensitiveKind.builtIn).subtracting([kind])) == nil)
        }
    }

    @Test func ordinaryTextPasses() throws {
        for text in ["Yarın saat 10:30'da görüşelim.", "func sum(_ a: Int) -> Int { a + 1 }", "İĞÜŞÖÇ ığüşöç 😀", "3.14159265358979",
                     "550e8400-e29b-41d4-a716-446655440000", "192.168.1.1", "d41d8cd98f00b204e9800998ecf8427e"] {
            #expect(try scan(text) == nil)
        }
    }

    @Test func ownRulesWork() throws {
        let scanner = try SensitiveScanner(kinds: [], rules: ["(?i)project-x", "^PRJ-\\d{4}$"])
        #expect(try scanner.find(in: "about Project-X") == .custom)
        #expect(try scanner.find(in: "PRJ-1234") == .custom)
        #expect(try scanner.find(in: "PRJ-12345") == nil)
    }

    @Test(arguments: ["", "(", "a*", "x|", String(repeating: "a", count: 501)])
    func uselessRulesAreRefused(_ rule: String) {
        #expect(throws: CodedError(.ruleInvalid)) { try SensitiveScanner(kinds: [], rules: [rule]) }
    }

    @Test(arguments: ["(a+)+$", "(a|aa)+$", "(.*a){20}$"])
    func slowRulesStopInTimeAndBlockSaving(_ rule: String) throws {
        let scanner = try SensitiveScanner(kinds: [], rules: [rule])
        let start = ContinuousClock.now
        #expect(throws: CodedError(.scanTimeout)) { try scanner.find(in: String(repeating: "a", count: 5_000) + "!") }
        #expect(start.duration(to: .now) < .seconds(3))
    }

    /// The largest text that is accepted, made to be as slow as possible for each check.
    @Test(arguments: ["1 ", "4", "TR33", "eyJ.", "://a:", "?a=", "BEGIN ", "bearer ", "Authorization:\"", "sk-", "ı"])
    func hugeTextsAreChecked(_ piece: String) throws {
        let text = String(repeating: piece, count: Limits.textBytes / piece.utf8.count)
        let start = ContinuousClock.now
        _ = try scan(text)
        #expect(start.duration(to: .now) < .seconds(10))
    }
}

@Suite struct SealedFileTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "sealed-\(UUID().uuidString)")
    private let vault = Vault(key: .init(size: .bits256))

    @Test func keepsDataPrivateAndNoticesChanges() throws {
        defer { do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) } }
        let url = folder.appending(path: "a/file")
        let file = SealedFile(url: url, context: SealContext(.settings, record: UUID(), schema: 1))
        #expect(try file.read(with: vault) == nil)
        try file.write(Data("made-up text".utf8), with: vault)
        try file.write(Data("made-up text 2".utf8), with: vault)
        #expect(try file.read(with: vault) == Data("made-up text 2".utf8))
        let manager = FileManager.default
        #expect(try manager.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
        #expect(try manager.attributesOfItem(atPath: url.deletingLastPathComponent().path)[.posixPermissions] as? Int == 0o700)
        var bytes = try Data(contentsOf: url)
        #expect(bytes.range(of: Data("made-up".utf8)) == nil)
        bytes[20] ^= 1
        try bytes.write(to: url)
        #expect(throws: CodedError(.recordDamaged)) { try file.read(with: vault) }
    }
}
