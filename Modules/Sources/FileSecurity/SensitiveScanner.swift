import Core
import Foundation

public enum SensitiveKind: String, Sendable, Codable, CaseIterable {
    case card, iban, tckn, jwt, privateKey, apiToken, linkSecret
    /// A rule written by the user.
    case custom

    /// Kinds that the user can switch off one by one.
    public static let builtIn: [SensitiveKind] = [.card, .iban, .tckn, .jwt, .privateKey, .apiToken, .linkSecret]
}

/// Looks for secrets in text. The built-in checks read the text a fixed number of times, so no input can make them hang.
public struct SensitiveScanner: Sendable {
    private let kinds: Set<SensitiveKind>
    private let rules: [GuardedPattern]
    private let budget: Duration

    /// Throws when a rule cannot be used. Leaving it out silently would let through what the user wanted to stop.
    public init(kinds: Set<SensitiveKind>, rules: [String] = [], budget: Duration = .milliseconds(250)) throws {
        self.kinds = kinds
        self.rules = try rules.map { try GuardedPattern($0) }
        self.budget = budget
    }

    /// The first kind that was found. Throws when the check could not finish, and then nothing may be saved.
    public func find(in text: String) throws -> SensitiveKind? {
        let bytes = Self.normalized(text)
        if kinds.contains(.privateKey), Self.hasPrivateKey(bytes) { return .privateKey }
        if kinds.contains(.jwt), Self.hasJWT(bytes) { return .jwt }
        if kinds.contains(.apiToken), Self.hasToken(bytes) { return .apiToken }
        if kinds.contains(.linkSecret), Self.hasLinkSecret(bytes) { return .linkSecret }
        if kinds.contains(.iban), Self.hasIBAN(bytes) { return .iban }
        if kinds.contains(.card) || kinds.contains(.tckn) {
            for sequence in Self.digitSequences(bytes) {
                if kinds.contains(.card), Self.hasCard(sequence) { return .card }
                if kinds.contains(.tckn), Self.hasTCKN(sequence) { return .tckn }
            }
        }
        let deadline = ContinuousClock.now + budget
        for rule in rules where try rule.matches(text, before: deadline) { return .custom }
        return nil
    }

    // MARK: Text

    /// One byte per character. Foreign digits, wide letters, special spaces and dashes become their plain form and
    /// invisible characters disappear, so they cannot hide a number. Everything else outside ASCII becomes 0.
    static func normalized(_ text: String) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            let value = scalar.value
            switch value {
            case 0..<128: bytes.append(UInt8(value))
            case 0xFF01...0xFF5E: bytes.append(UInt8(value - 0xFEE0))
            case 0xAD, 0x200B...0x200F, 0x202A...0x202E, 0x2060...0x2064, 0x2066...0x2069, 0xFEFF: continue
            case 0x2010...0x2015, 0x2212, 0xFE58, 0xFE63: bytes.append(UInt8(ascii: "-"))
            default:
                if let digit = scalar.properties.numericType == .decimal ? scalar.properties.numericValue : nil {
                    bytes.append(UInt8(ascii: "0") + UInt8(digit))
                } else {
                    bytes.append(scalar.properties.isWhitespace ? UInt8(ascii: " ") : 0)
                }
            }
        }
        return bytes
    }

    private static func isDigit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }
    private static func isLetter(_ byte: UInt8) -> Bool { (65...90).contains(byte) || (97...122).contains(byte) }
    private static func isTokenByte(_ byte: UInt8) -> Bool {
        isDigit(byte) || isLetter(byte) || byte == UInt8(ascii: "_") || byte == UInt8(ascii: "-")
    }
    private static func isSeparator(_ byte: UInt8) -> Bool {
        [UInt8(ascii: " "), UInt8(ascii: "-"), UInt8(ascii: "."), 9, 10, 13].contains(byte)
    }
    private static func lowercased(_ byte: UInt8) -> UInt8 { (65...90).contains(byte) ? byte + 32 : byte }

    private static func matches(_ bytes: [UInt8], at index: Int, _ word: [UInt8], ignoringCase: Bool = false) -> Bool {
        guard index >= 0, index + word.count <= bytes.count else { return false }
        for offset in word.indices {
            let byte = bytes[index + offset]
            if (ignoringCase ? lowercased(byte) : byte) != word[offset] { return false }
        }
        return true
    }

    // MARK: Numbers

    /// Groups of digits with at most three separators between them, such as "4111 1111 1111 1111".
    static func digitSequences(_ bytes: [UInt8]) -> [[[UInt8]]] {
        var sequences: [[[UInt8]]] = []
        var groups: [[UInt8]] = []
        var group: [UInt8] = []
        var gap = 0
        func closeGroup() { if !group.isEmpty { groups.append(group); group = [] } }
        func closeSequence() { closeGroup(); if !groups.isEmpty { sequences.append(groups); groups = [] } }
        for byte in bytes {
            if isDigit(byte) {
                group.append(byte - 48)
                gap = 0
            } else if isSeparator(byte), gap < 3 {
                closeGroup()
                gap += 1
            } else {
                closeSequence()
                gap = 0
            }
        }
        closeSequence()
        return sequences
    }

    /// Tries every run of whole groups, because a date or security code may follow the number.
    static func hasCard(_ groups: [[UInt8]]) -> Bool {
        let digits = Array(groups.joined())
        guard digits.count >= 13 else { return false }
        var ends: Set<Int> = [], starts: [Int] = [], position = 0
        for group in groups {
            starts.append(position)
            position += group.count
            ends.insert(position)
        }
        for start in starts where digits.count - start >= 13 {
            for length in cardLengths(digits[start..<(start + 4)])
            where ends.contains(start + length) && passesLuhn(digits[start..<(start + length)]) { return true }
        }
        return false
    }

    static func passesLuhn(_ digits: some BidirectionalCollection<UInt8>) -> Bool {
        var sum = 0
        for (offset, digit) in digits.reversed().enumerated() {
            let value = Int(digit) * (offset % 2 == 0 ? 1 : 2)
            sum += value > 9 ? value - 9 : value
        }
        return sum % 10 == 0
    }

    /// Number ranges and lengths of card networks. Without them one in ten random numbers would be taken for a card.
    static func cardLengths(_ prefix: ArraySlice<UInt8>) -> [Int] {
        switch prefix.reduce(0, { $0 * 10 + Int($1) }) {
        case 4000...4999: [13, 16, 19]
        case 5100...5599, 2221...2720, 2200...2204, 9792: [16]
        case 3400...3499, 3700...3799: [15]
        case 3000...3059, 3095, 3600...3699, 3800...3999: [14, 15, 16, 17, 18, 19]
        case 3528...3589, 6011, 6200...6299, 6440...6599, 8100...8171: [16, 17, 18, 19]
        case 5018, 5020, 5038, 5893, 6304, 6759, 6761...6763: [13, 14, 15, 16, 17, 18, 19]
        default: []
        }
    }

    /// The whole number alone, or one unbroken group of eleven digits.
    static func hasTCKN(_ groups: [[UInt8]]) -> Bool {
        groups.contains(where: isTCKN) || isTCKN(Array(groups.joined().prefix(12)))
    }

    static func isTCKN(_ digits: [UInt8]) -> Bool {
        guard digits.count == 11, digits[0] != 0 else { return false }
        let d = digits.map(Int.init)
        let odd = d[0] + d[2] + d[4] + d[6] + d[8]
        let even = d[1] + d[3] + d[5] + d[7]
        return d[9] == ((7 * odd - even) % 10 + 10) % 10 && d[10] == d[0..<10].reduce(0, +) % 10
    }

    private static let ibanLengths: [String: Int] = [
        "AD": 24, "AE": 23, "AL": 28, "AT": 20, "AZ": 28, "BA": 20, "BE": 16, "BG": 22, "BH": 22, "BI": 27, "BR": 29,
        "BY": 28, "CH": 21, "CR": 22, "CY": 28, "CZ": 24, "DE": 22, "DJ": 27, "DK": 18, "DO": 28, "EE": 20, "EG": 29,
        "ES": 24, "FI": 18, "FK": 18, "FO": 18, "FR": 27, "GB": 22, "GE": 22, "GI": 23, "GL": 18, "GR": 27, "GT": 28,
        "HN": 28, "HR": 21, "HU": 28, "IE": 22, "IL": 23, "IQ": 23, "IS": 26, "IT": 27, "JO": 30, "KW": 30, "KZ": 20,
        "LB": 28, "LC": 32, "LI": 21, "LT": 20, "LU": 20, "LV": 21, "LY": 25, "MC": 27, "MD": 24, "ME": 22, "MK": 19,
        "MN": 20, "MR": 27, "MT": 31, "MU": 30, "NI": 28, "NL": 18, "NO": 15, "OM": 23, "PK": 24, "PL": 28, "PS": 29,
        "PT": 25, "QA": 29, "RO": 24, "RS": 22, "RU": 33, "SA": 24, "SC": 31, "SD": 18, "SE": 24, "SI": 19, "SK": 24,
        "SM": 27, "SO": 23, "ST": 25, "SV": 28, "TL": 23, "TN": 24, "TR": 26, "UA": 29, "VA": 22, "VG": 24, "XK": 20,
        "YE": 30,
    ]

    static func hasIBAN(_ bytes: [UInt8]) -> Bool {
        for start in bytes.indices.dropLast(14) where isLetter(bytes[start]) && isLetter(bytes[start + 1]) {
            if start > 0, isLetter(bytes[start - 1]) || isDigit(bytes[start - 1]) { continue }
            let country = String(decoding: [bytes[start] & 0xDF, bytes[start + 1] & 0xDF], as: UTF8.self)
            guard let length = ibanLengths[country] else { continue }
            var characters = [bytes[start], bytes[start + 1]]
            var index = start + 2
            var gap = 0
            while index < bytes.count, characters.count < length {
                let byte = bytes[index]
                if isDigit(byte) || isLetter(byte) {
                    characters.append(byte)
                    gap = 0
                } else if isSeparator(byte), gap < 3 { gap += 1 } else { break }
                index += 1
            }
            guard characters.count == length, isDigit(characters[2]), isDigit(characters[3]) else { continue }
            if index < bytes.count, isDigit(bytes[index]) || isLetter(bytes[index]) { continue }
            if remainder97(characters) == 1 { return true }
        }
        return false
    }

    private static func remainder97(_ characters: [UInt8]) -> Int {
        var remainder = 0
        for byte in characters[4...] + characters[..<4] {
            if isDigit(byte) { remainder = (remainder * 10 + Int(byte - 48)) % 97 } else {
                remainder = (remainder * 100 + Int((byte & 0xDF) - 55)) % 97
            }
        }
        return remainder
    }

    // MARK: Keys and tokens

    private static func hasPrivateKey(_ bytes: [UInt8]) -> Bool {
        let begin = Array("BEGIN ".utf8), key = Array("PRIVATE KEY".utf8), putty = Array("PuTTY-User-Key-File".utf8)
        for index in bytes.indices where bytes[index] == key[0] {
            if matches(bytes, at: index, putty) { return true }
            guard matches(bytes, at: index, key) else { continue }
            for offset in 0...30 where matches(bytes, at: index - begin.count - offset, begin) { return true }
        }
        return false
    }

    /// Three parts joined by dots, where the first is a JSON object that names an algorithm.
    private static func hasJWT(_ bytes: [UInt8]) -> Bool {
        let dot = UInt8(ascii: ".")
        for run in bytes.split(whereSeparator: { !isTokenByte($0) && $0 != dot }) where run.count > 20 {
            let parts = run.split(separator: dot, omittingEmptySubsequences: false)
            guard parts.count >= 3 else { continue }
            for index in 0..<(parts.count - 2) where parts[index].first == UInt8(ascii: "e") && !parts[index + 1].isEmpty {
                guard (8...4_096).contains(parts[index].count) else { continue }
                var text = String(decoding: parts[index], as: UTF8.self)
                    .replacing("-", with: "+").replacing("_", with: "/")
                text += String(repeating: "=", count: (4 - text.count % 4) % 4)
                guard let data = Data(base64Encoded: text) else { continue }
                do {
                    if let header = try JSONSerialization.jsonObject(with: data) as? [String: Any], header["alg"] != nil { return true }
                } catch { continue } // not JSON, so not a token of this kind
            }
        }
        return false
    }

    /// Prefix and the least number of characters that must follow it.
    private static let tokenPrefixes: [(prefix: [UInt8], rest: Int)] = [
        ("sk-", 20), ("sk_live_", 10), ("sk_test_", 10), ("rk_live_", 10), ("rk_test_", 10), ("whsec_", 20),
        ("ghp_", 30), ("gho_", 30), ("ghu_", 30), ("ghs_", 30), ("ghr_", 30), ("github_pat_", 20), ("glpat-", 16),
        ("xoxb-", 10), ("xoxp-", 10), ("xoxa-", 10), ("xoxr-", 10), ("xoxs-", 10), ("xapp-", 10),
        ("AKIA", 16), ("ASIA", 16), ("AIza", 30), ("ya29.", 20), ("GOCSPX-", 20),
        ("npm_", 30), ("pypi-", 30), ("SG.", 20), ("dop_v1_", 30), ("hf_", 30), ("shpat_", 20), ("shpss_", 20),
        ("sq0csp-", 20), ("AGE-SECRET-KEY-", 20), ("dckr_pat_", 20), ("lin_api_", 20), ("secret_", 40), ("ntn_", 30),
    ].map { (Array($0.0.utf8), $0.1) }
    private static let tokenStarts = Set(tokenPrefixes.map { $0.prefix[0] })

    private static func hasToken(_ bytes: [UInt8]) -> Bool {
        let authorization = Array("authorization".utf8), bearer = Array("bearer".utf8)
        for index in bytes.indices {
            let isStart = index == 0 || !isTokenByte(bytes[index - 1])
            guard isStart else { continue }
            if tokenStarts.contains(bytes[index]) {
                for (prefix, rest) in tokenPrefixes where matches(bytes, at: index, prefix) {
                    if tokenLength(bytes, from: index + prefix.count) >= rest { return true }
                }
            }
            if matches(bytes, at: index, bearer, ignoringCase: true) {
                let value = skipBlanks(bytes, from: index + bearer.count)
                if value > index + bearer.count, tokenLength(bytes, from: value) >= 16 { return true }
            }
            if matches(bytes, at: index, authorization, ignoringCase: true) {
                // "Authorization: Basic abc", also with quotes as in JSON.
                var next = skipBlanks(bytes, from: index + authorization.count, quotes: true)
                guard next < bytes.count, bytes[next] == UInt8(ascii: ":") || bytes[next] == UInt8(ascii: "=") else { continue }
                next = skipBlanks(bytes, from: next + 1, quotes: true)
                let scheme = tokenLength(bytes, from: next)
                let value = skipBlanks(bytes, from: next + scheme)
                if scheme >= 16 || (scheme > 0 && value > next + scheme && tokenLength(bytes, from: value) >= 6) { return true }
            }
        }
        return false
    }

    private static func tokenLength(_ bytes: [UInt8], from start: Int) -> Int {
        var index = start
        while index < bytes.count, index - start < 64,
              isTokenByte(bytes[index]) || [UInt8(ascii: "."), UInt8(ascii: "+"), UInt8(ascii: "/"), UInt8(ascii: "=")].contains(bytes[index]) {
            index += 1
        }
        return index - start
    }

    private static func skipBlanks(_ bytes: [UInt8], from start: Int, quotes: Bool = false) -> Int {
        var index = start
        while index < bytes.count, index - start < 16,
              bytes[index] == 32 || bytes[index] == 9 || (quotes && (bytes[index] == 34 || bytes[index] == 39)) { index += 1 }
        return index
    }

    // MARK: Links

    private static let secretNames: Set<String> = [
        "token", "access_token", "refresh_token", "id_token", "auth_token", "authtoken", "accesstoken", "oauth_token", "auth",
        "code", "client_secret", "secret", "api_key", "apikey", "api-key", "x-api-key", "password", "passwd", "pwd", "pass",
        "session", "session_id", "sessionid", "session_token", "sig", "signature", "jwt", "otp", "ticket", "magic", "invite_token",
        "reset_token", "x-amz-signature", "x-amz-credential", "x-amz-security-token", "x-goog-signature", "x-goog-credential",
        "sharedaccesssignature", "private_token", "credential", "credentials",
    ]

    private static func hasLinkSecret(_ bytes: [UInt8]) -> Bool {
        let scheme = Array("://".utf8), entity = Array("amp;".utf8)
        for index in bytes.indices {
            switch bytes[index] {
            case UInt8(ascii: ":") where matches(bytes, at: index, scheme):
                if hasUserInfo(bytes, from: index + scheme.count, isWeb: endsWithWebScheme(bytes, before: index)) { return true }
            case UInt8(ascii: "?"), UInt8(ascii: "&"), UInt8(ascii: "#"):
                var start = index + 1
                if matches(bytes, at: start, entity) { start += entity.count }
                var end = start
                while end < bytes.count, end - start < 80, isTokenByte(bytes[end]) || bytes[end] == UInt8(ascii: "%")
                        || bytes[end] == UInt8(ascii: ".") { end += 1 }
                guard end > start, end + 1 < bytes.count, bytes[end] == UInt8(ascii: "="), bytes[end + 1] > 32,
                      bytes[end + 1] != UInt8(ascii: "&") else { continue }
                let name = String(decoding: bytes[start..<end], as: UTF8.self)
                if secretNames.contains((name.removingPercentEncoding ?? name).lowercased()) { return true }
            default: continue
            }
        }
        return false
    }

    private static func endsWithWebScheme(_ bytes: [UInt8], before index: Int) -> Bool {
        matches(bytes, at: index - 4, Array("http".utf8), ignoringCase: true)
            || matches(bytes, at: index - 5, Array("https".utf8), ignoringCase: true)
    }

    /// "user:password@host" anywhere, or any "user@host" in a web link. "ssh://git@host" is not a secret.
    private static func hasUserInfo(_ bytes: [UInt8], from start: Int, isWeb: Bool) -> Bool {
        var hasPassword = false
        for index in start..<min(bytes.count, start + 512) {
            switch bytes[index] {
            case UInt8(ascii: "@"): return index > start && (isWeb || hasPassword)
            case UInt8(ascii: ":"): hasPassword = index + 1 < bytes.count && bytes[index + 1] != UInt8(ascii: "@")
            case 0...32, UInt8(ascii: "/"), UInt8(ascii: "?"), UInt8(ascii: "#"), UInt8(ascii: "\""), UInt8(ascii: "<"): return false
            default: continue
            }
        }
        return false
    }
}
