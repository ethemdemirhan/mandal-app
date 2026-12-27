import Foundation
import Observability
import os

/// Treats log events from the service as untrusted: hostile content may have taken the service over.
final class ServiceEventGate: NSObject, ServiceEventReceiverXPC, Sendable {
    static let maximumEvents = 50
    private let trace: TraceContext
    private let log: EventLog
    private let state = OSAllocatedUnfairLock(initialState: (accepted: 0, received: 0, rejectionReported: false))

    init(trace: TraceContext, log: EventLog) {
        self.trace = trace
        self.log = log
    }

    /// Waits for events that the reply has overtaken. The count comes from the service, so it is bounded.
    func waitForEvents(_ count: Int) async {
        let expected = min(max(0, count), Self.maximumEvents)
        for _ in 0..<200 {
            if state.withLock({ $0.received }) >= expected { return }
            do { try await Task.sleep(for: .milliseconds(5)) } catch { break }
        }
        let missing = expected - state.withLock { $0.received }
        if missing > 0 {
            log.emit(.recordsDropped, .serviceClient, trace: trace, fields: LogFields(recordCount: missing))
        }
    }

    func receive(_ record: Data) {
        defer { state.withLock { $0.received += 1 } }
        if let valid = validated(record), state.withLock({ state in
            guard state.accepted < Self.maximumEvents else { return false }
            state.accepted += 1
            return true
        }) {
            return log.forward(valid)
        }
        // Reported once per request, so a hostile service cannot flood the log this way either.
        let isFirst = state.withLock { state in
            defer { state.rejectionReported = true }
            return !state.rejectionReported
        }
        if isFirst { log.emit(.serviceEventRejected, .serviceClient, trace: trace) }
    }

    private func validated(_ data: Data) -> LogRecord? {
        guard data.count <= Wire.maximumMessageBytes else { return nil }
        let record: LogRecord
        do { record = try JSONDecoder().decode(LogRecord.self, from: data) } catch { return nil }
        // Only steps may come from the service. The app alone decides how an operation ended.
        guard record.event == .stepFinished, record.level <= .info, record.component.runsInService,
              record.trace?.traceId == trace.traceId, record.trace?.parentSpanId != nil,
              abs(record.timestamp.timeIntervalSinceNow) < 86_400 else { return nil }
        return record
    }
}
