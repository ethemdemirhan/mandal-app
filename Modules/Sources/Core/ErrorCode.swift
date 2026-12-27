/// Permanent and unique. Never reuse or rename a published code.
public enum ErrorCode: String, Sendable, Codable, CaseIterable {
    case keyMissing = "KEY_MISSING"
    case keyDamaged = "KEY_DAMAGED"
    case keyAccessDenied = "KEY_ACCESS_DENIED"
    case keyStoreFailed = "KEY_STORE_FAILED"
    case recordDamaged = "RECORD_DAMAGED"
    case recordSealFailed = "RECORD_SEAL_FAILED"
    case logReadFailed = "LOG_READ_FAILED"
    case logWriteFailed = "LOG_WRITE_FAILED"
    case exportFailed = "EXPORT_FAILED"
    case serviceCrashed = "SERVICE_CRASHED"
    case serviceTimeout = "SERVICE_TIMEOUT"
    case serviceProtocolError = "SERVICE_PROTOCOL_ERROR"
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
        case .logReadFailed: "Log files could not be read"
        case .logWriteFailed: "Log file could not be written"
        case .exportFailed: "Diagnostics file could not be written"
        case .serviceCrashed: "Parser service stopped before it finished"
        case .serviceTimeout: "Parser service did not finish within the time limit"
        case .serviceProtocolError: "Parser service sent or received an invalid message"
        case .internalError: "An unexpected internal error stopped the operation"
        }
    }
}

/// The only error type that crosses module borders. Carries no system error text.
public struct CodedError: Error, Hashable, Sendable {
    public let code: ErrorCode
    public init(_ code: ErrorCode) { self.code = code }
}
