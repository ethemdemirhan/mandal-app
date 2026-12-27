/// Permanent and unique. Never reuse or rename a published code.
public enum ErrorCode: String, Sendable, Codable, CaseIterable {
    case keyMissing = "KEY_MISSING"
    case keyDamaged = "KEY_DAMAGED"
    case keyAccessDenied = "KEY_ACCESS_DENIED"
    case keyStoreFailed = "KEY_STORE_FAILED"
    case recordDamaged = "RECORD_DAMAGED"
    case recordSealFailed = "RECORD_SEAL_FAILED"
    case fileReadFailed = "FILE_READ_FAILED"
    case fileWriteFailed = "FILE_WRITE_FAILED"
    case settingsDamaged = "SETTINGS_DAMAGED"
    case scanTimeout = "SCAN_TIMEOUT"
    case ruleInvalid = "RULE_INVALID"
    case searchTimeout = "SEARCH_TIMEOUT"
    case contentTooLarge = "CONTENT_TOO_LARGE"
    case contentUnsupported = "CONTENT_UNSUPPORTED"
    case contentDamaged = "CONTENT_DAMAGED"
    case ocrFailed = "OCR_FAILED"
    case archiveDamaged = "ARCHIVE_DAMAGED"
    case archiveTooNew = "ARCHIVE_TOO_NEW"
    case recordMissing = "RECORD_MISSING"
    case logReadFailed = "LOG_READ_FAILED"
    case logWriteFailed = "LOG_WRITE_FAILED"
    case exportFailed = "EXPORT_FAILED"
    case serviceCrashed = "SERVICE_CRASHED"
    case serviceTimeout = "SERVICE_TIMEOUT"
    case serviceProtocolError = "SERVICE_PROTOCOL_ERROR"
    case unlockFailed = "UNLOCK_FAILED"
    case internalError = "INTERNAL_ERROR"

    /// Text in the log. The interface uses the String Catalog instead.
    public var message: String {
        switch self {
        case .keyMissing: "Stored data exists but its key is not in the keychain"
        case .keyDamaged: "The key in the keychain is damaged or belongs to another Mac"
        case .keyAccessDenied: "The keychain did not allow access to the key"
        case .keyStoreFailed: "The keychain could not complete the request"
        case .recordDamaged: "Encrypted data was changed, damaged or sealed for another place"
        case .recordSealFailed: "Data could not be encrypted"
        case .fileReadFailed: "Private data file could not be read"
        case .fileWriteFailed: "Private data file could not be written"
        case .settingsDamaged: "Protected settings could not be verified, so capture stays off"
        case .scanTimeout: "The check for sensitive data exceeded its time limit, so nothing was saved"
        case .ruleInvalid: "A rule for sensitive data is not a valid pattern"
        case .searchTimeout: "Search with a regular expression exceeded its time limit"
        case .contentTooLarge: "Copied content is larger than the limit for its kind"
        case .contentUnsupported: "Copied content has a format that is not accepted"
        case .contentDamaged: "Copied content is damaged or does not match its declared type"
        case .ocrFailed: "Text recognition failed, so the picture could not be checked"
        case .archiveDamaged: "Archive database could not be opened or used"
        case .archiveTooNew: "Archive was made by a newer version of the app"
        case .recordMissing: "Record or its data does not exist"
        case .logReadFailed: "Log files could not be read"
        case .logWriteFailed: "Log file could not be written"
        case .exportFailed: "Exported file could not be written"
        case .serviceCrashed: "Parser service stopped before it finished"
        case .serviceTimeout: "Parser service did not finish within the time limit"
        case .serviceProtocolError: "Parser service sent or received an invalid message"
        case .unlockFailed: "The user could not be verified, so nothing was shown"
        case .internalError: "An unexpected internal error stopped the operation"
        }
    }
}

/// The only error type that crosses module borders. Carries no system error text.
public struct CodedError: Error, Hashable, Sendable {
    public let code: ErrorCode
    public init(_ code: ErrorCode) { self.code = code }
}
