import Core
import Foundation

/// A regular expression from the user that cannot freeze the app: length limit, time limit and cancellation.
public struct GuardedPattern: @unchecked Sendable { // NSRegularExpression is immutable and documented as thread-safe
    public static let maximumLength = 500
    private let expression: NSRegularExpression

    public init(_ pattern: String, ignoresCase: Bool = false) throws {
        guard !pattern.isEmpty, pattern.count <= Self.maximumLength else { throw CodedError(.ruleInvalid) }
        do { expression = try NSRegularExpression(pattern: pattern, options: ignoresCase ? .caseInsensitive : []) } catch { throw CodedError(.ruleInvalid) }
        // A pattern that matches nothing at all, such as "a*", would match every text.
        guard expression.firstMatch(in: "", range: NSRange(location: 0, length: 0)) == nil else { throw CodedError(.ruleInvalid) }
    }

    /// Throws `SCAN_TIMEOUT` when the answer is not known in time.
    public func matches(_ text: String, before deadline: ContinuousClock.Instant) throws -> Bool {
        var found = false, isLate = ContinuousClock.now >= deadline, isBroken = false
        if !isLate {
            expression.enumerateMatches(
                in: text, options: [.reportProgress, .reportCompletion], range: NSRange(location: 0, length: text.utf16.count)
            ) { match, flags, stop in
                if match != nil {
                    found = true
                    stop.pointee = true
                } else if flags.contains(.internalError) {
                    isBroken = true
                } else if ContinuousClock.now >= deadline || Task.isCancelled {
                    isLate = !flags.contains(.completed)
                    stop.pointee = true
                }
            }
        }
        if found { return true }
        if isLate || isBroken { throw CodedError(.scanTimeout) }
        return false
    }
}
