import Foundation
import Testing
@testable import FileSecurity

@Suite struct ViewLockTests {
    private let start = ContinuousClock.now

    @Test func offMeansNeverLocked() {
        var lock = ViewLock()
        #expect(!lock.isLocked(at: start))
        lock.lock()
        #expect(!lock.isLocked(at: start + .seconds(9_999)))
    }

    @Test func startsLockedAndLocksAgainWhenNotUsed() {
        var lock = ViewLock(isEnabled: true)
        #expect(lock.isLocked(at: start))
        lock.unlock(at: start)
        #expect(!lock.isLocked(at: start + .seconds(299)) && lock.isLocked(at: start + .seconds(300)))
        lock.use(at: start + .seconds(200))
        #expect(!lock.isLocked(at: start + .seconds(499)) && lock.isLocked(at: start + .seconds(500)))
    }

    @Test func useNeverOpensALock() {
        var lock = ViewLock(isEnabled: true)
        lock.use(at: start)
        #expect(lock.isLocked(at: start))
        lock.unlock(at: start)
        lock.use(at: start + .seconds(301))
        #expect(lock.isLocked(at: start + .seconds(301)))
        lock.unlock(at: start)
        lock.lock()
        #expect(lock.isLocked(at: start))
    }

    @Test func switchingOnLocksEvenAfterEarlierUse() {
        var lock = ViewLock()
        lock.use(at: start)
        lock.isEnabled = true
        #expect(lock.isLocked(at: start))
    }
}
