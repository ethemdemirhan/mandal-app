/// Closed vocabularies. Every text value in a log line comes from one of these enums,
/// so clipboard content, a query, a file name or a path has no way into the log.

public enum LogLevel: String, Sendable, Codable, CaseIterable, Comparable {
    case debug = "DEBUG", info = "INFO", warn = "WARN", error = "ERROR"

    private var rank: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warn: 2
        case .error: 3
        }
    }

    public static func < (left: LogLevel, right: LogLevel) -> Bool { left.rank < right.rank }
}

public enum LogComponent: String, Sendable, Codable, CaseIterable {
    case app = "App"
    case keyStore = "Security.KeyStore"
    case vault = "Security.Vault"
    case serviceClient = "ServiceBridge.Client"
    case parser = "Service.Parser"
    case observability = "Observability"

    /// Components allowed to report from inside the parser service.
    public var runsInService: Bool { self == .parser }
}

public enum LogStep: String, Sendable, Codable, CaseIterable {
    case keyLoad = "key.load"
    case keyErase = "key.erase"
    case recordSeal = "record.seal"
    case recordOpen = "record.open"
    case serviceRequest = "xpc.request"
    case serviceCheck = "service.check"

    var message: String {
        switch self {
        case .keyLoad: "Key was read from the keychain or created"
        case .keyErase: "Key was removed from the keychain"
        case .recordSeal: "Data was encrypted"
        case .recordOpen: "Data was decrypted and verified"
        case .serviceRequest: "Service request finished"
        case .serviceCheck: "Service answered from its own process"
        }
    }
}

public enum LogOutcome: String, Sendable, Codable, CaseIterable { case ok, failed, cancelled }

public enum EventName: String, Sendable, Codable, CaseIterable {
    case appStarted = "app.started"
    case languageChanged = "settings.language_changed"
    case logPolicyChanged = "settings.log_changed"
    case checkStarted = "check.started"
    case checkCompleted = "check.completed"
    case checkFailed = "check.failed"
    case checkCancelled = "check.cancelled"
    case stepFinished = "step.finished"
    case serviceEventRejected = "service.event_rejected"
    case recordsDropped = "log.records_dropped"

    public var level: LogLevel {
        switch self {
        case .checkFailed: .error
        case .recordsDropped, .serviceEventRejected: .warn
        default: .info
        }
    }

    var message: String {
        switch self {
        case .appStarted: "Application started"
        case .languageChanged: "Interface language was changed"
        case .logPolicyChanged: "Size or storage time of the log was changed"
        case .checkStarted: "Self check started"
        case .checkCompleted: "Self check completed"
        case .checkFailed: "Self check failed"
        case .checkCancelled: "Self check was cancelled"
        case .stepFinished: "Step finished"
        case .serviceEventRejected: "A log event from the service was rejected because it was not valid for this request"
        case .recordsDropped: "Earlier log records could not be written and were dropped"
        }
    }
}
