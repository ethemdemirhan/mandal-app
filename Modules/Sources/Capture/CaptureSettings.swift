import Core
import FileSecurity
import Foundation

/// What may be saved. Stored encrypted, so another program cannot switch a protection off unnoticed.
public struct CaptureSettings: Sendable, Codable, Equatable {
    /// Everything is off until the user has decided on the first screen.
    public var enabledKinds: Set<ItemKind> = []
    public var isPaused = false
    public var acceptsOtherDevices = false
    public var sensitiveKinds = Set(SensitiveKind.builtIn)
    public var customRules: [String] = []
    public var excludedApps = Self.passwordManagers
    public var hasSeenWelcome = false
    /// Ask who is there before saved content is shown.
    public var locksViewing = false
    /// Permission for the folder with screenshots. Contains its path, so it is kept only here, encrypted.
    public var screenshotFolder: Data?
    /// Days until a record that is not pinned, tagged or in a folder goes to the trash.
    public var retentionDays: [ItemKind: Int] = Self.standardRetention
    public static let retentionChoices = [1, 3, 7, 15, 30]
    private static let standardRetention: [ItemKind: Int] = [.text: 7, .link: 7, .image: 7]

    public init() {}

    /// A value that an older version did not know gets its safe default.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func value<Value: Decodable>(_ key: CodingKeys, _ standard: Value) throws -> Value {
            try values.decodeIfPresent(Value.self, forKey: key) ?? standard
        }
        let standard = Self()
        enabledKinds = try value(.enabledKinds, standard.enabledKinds)
        isPaused = try value(.isPaused, standard.isPaused)
        acceptsOtherDevices = try value(.acceptsOtherDevices, standard.acceptsOtherDevices)
        sensitiveKinds = try value(.sensitiveKinds, standard.sensitiveKinds)
        customRules = try value(.customRules, standard.customRules)
        excludedApps = try value(.excludedApps, standard.excludedApps)
        hasSeenWelcome = try value(.hasSeenWelcome, standard.hasSeenWelcome)
        locksViewing = try value(.locksViewing, standard.locksViewing)
        screenshotFolder = try values.decodeIfPresent(Data.self, forKey: .screenshotFolder)
        retentionDays = try value(.retentionDays, standard.retentionDays).filter { Self.retentionChoices.contains($0.value) }
            .merging(standard.retentionDays) { own, _ in own }
    }

    public static let passwordManagers = [
        "com.apple.Passwords", "com.apple.keychainaccess",
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop", "org.keepassxc.keepassxc",
        "org.keepassx.keepassxc", "me.proton.pass.electron", "com.nordsec.nordpass", "com.sibersystems.RoboFormMac",
        "com.SiberSystems.RoboForm", "com.lastpass.LastPass", "com.lastpass.lastpassmacdesktop", "in.sinew.Enpass-Desktop",
        "com.keepersecurity.passwordmanager", "com.hicknhacksoftware.MacPass",
    ]

    /// Helpers of an app have its identifier followed by a dot.
    public func excludes(_ app: String) -> Bool {
        let app = app.lowercased()
        return excludedApps.contains { app == $0.lowercased() || app.hasPrefix($0.lowercased() + ".") }
    }

    public func scanner() throws -> SensitiveScanner { try SensitiveScanner(kinds: sensitiveKinds, rules: customRules) }
}

/// Reads and writes the encrypted settings.
public struct CaptureSettingsStore: Sendable {
    // Fixed values are part of the file format.
    private static let record = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
    private let file: SealedFile

    public init(url: URL) { file = SealedFile(url: url, context: SealContext(.settings, record: Self.record, schema: 1)) }

    public var exists: Bool { file.exists }
    public func delete() throws { try file.delete() }

    /// Throws instead of falling back, because the defaults could be weaker than what the user had chosen.
    public func load(with vault: Vault) throws -> CaptureSettings {
        do {
            guard let data = try file.read(with: vault) else { return CaptureSettings() }
            return try JSONDecoder().decode(CaptureSettings.self, from: data)
        } catch let error as CodedError where error.code == .fileReadFailed { throw error } catch {
            throw CodedError(.settingsDamaged)
        }
    }

    public func save(_ settings: CaptureSettings, with vault: Vault) throws {
        let data: Data
        do { data = try JSONEncoder().encode(settings) } catch { throw CodedError(.internalError) }
        try file.write(data, with: vault)
    }
}
