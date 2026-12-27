import Foundation

/// Decides whether saved content may be shown. Saving goes on while it is locked.
public struct ViewLock: Sendable, Equatable {
    /// Locked again when nothing was done with the content for this long.
    public static let idleTime = Duration.seconds(300)

    public var isEnabled: Bool { didSet { if !oldValue, isEnabled { lastUse = nil } } }
    /// Nil means locked.
    private var lastUse: ContinuousClock.Instant?

    public init(isEnabled: Bool = false) { self.isEnabled = isEnabled }

    /// The clock also counts while the Mac sleeps.
    public func isLocked(at now: ContinuousClock.Instant) -> Bool {
        guard isEnabled else { return false }
        guard let lastUse else { return true }
        return now - lastUse >= Self.idleTime
    }

    public mutating func unlock(at now: ContinuousClock.Instant) { lastUse = now }
    public mutating func lock() { lastUse = nil }

    /// Using the content keeps it open. It never opens a lock.
    public mutating func use(at now: ContinuousClock.Instant) { if !isLocked(at: now) { lastUse = now } }
}
