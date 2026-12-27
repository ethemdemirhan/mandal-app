import Core
import Foundation
import Observability
import os
import Testing
@testable import ServiceBridge

final class MemorySink: LogSink {
    private let state = OSAllocatedUnfairLock(initialState: [LogRecord]())
    var records: [LogRecord] { state.withLock { $0 } }
    func write(_ record: LogRecord) -> Bool { state.withLock { $0.append(record) }; return true }
}

/// Runs a real XPC connection to an anonymous listener inside the test process.
private final class Harness {
    let sink = MemorySink()
    private let listener = NSXPCListener.anonymous()
    private let host: ServiceHost
    let client: ServiceClient

    init(clientRequirement: String? = nil, serviceRequirement: String? = nil, handler: @escaping ServiceHost.Handler) {
        host = ServiceHost(requirement: serviceRequirement, localSinks: [], handler: handler)
        listener.delegate = host
        listener.resume()
        let endpoint = OSAllocatedUnfairLock(uncheckedState: listener.endpoint)
        client = ServiceClient(requirement: clientRequirement, log: EventLog(sinks: [sink])) {
            NSXPCConnection(listenerEndpoint: endpoint.withLockUnchecked { $0 })
        }
    }

    deinit { listener.invalidate() }
}

@Suite struct ConnectionTests {
    @Test func traceCrossesTheBorderUnbroken() async throws {
        let harness = Harness { _, log in try await log.span(.serviceCheck, .parser) {} }
        let root = TraceContext.root()
        try await TraceContext.$current.withValue(root) {
            try await harness.client.perform(.check, timeout: .seconds(10))
        }
        let records = harness.sink.records
        #expect(records.map(\.fields.step) == [.serviceCheck, .serviceRequest])
        #expect(records.allSatisfy { $0.trace?.traceId == root.traceId && $0.fields.outcome == .ok })
        #expect(records.first?.trace?.parentSpanId == records.last?.trace?.spanId)
    }

    @Test func serviceErrorsArriveAsCodes() async {
        let coded = Harness { _, _ in throw CodedError(.recordDamaged) }
        await #expect(throws: CodedError(.recordDamaged)) { try await coded.client.perform(.check, timeout: .seconds(10)) }
        let foreign = Harness { _, _ in throw CocoaError(.fileReadNoPermission) }
        await #expect(throws: CodedError(.internalError)) { try await foreign.client.perform(.check, timeout: .seconds(10)) }
    }

    @Test func stuckServiceTimesOutAndIsCancelled() async throws {
        let wasCancelled = OSAllocatedUnfairLock(initialState: false)
        let harness = Harness { _, _ in
            do { try await Task.sleep(for: .seconds(20)) } catch {
                wasCancelled.withLock { $0 = true }
                throw error
            }
        }
        await #expect(throws: CodedError(.serviceTimeout)) {
            try await harness.client.perform(.check, timeout: .milliseconds(100))
        }
        for _ in 0..<200 where !wasCancelled.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(wasCancelled.withLock { $0 })
        #expect(harness.sink.records.last?.fields.outcome == .failed)
    }

    @Test func cancellationReachesTheCaller() async {
        let harness = Harness { _, _ in try await Task.sleep(for: .seconds(20)) }
        let client = harness.client
        let task = Task { try await client.perform(.check, timeout: .seconds(20)) }
        do { try await Task.sleep(for: .milliseconds(50)) } catch { Issue.record("sleep was cancelled") }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(harness.sink.records.last?.fields.outcome == .cancelled)
    }

    @Test func foreignPeerIsRefusedOnBothSides() async {
        let wasReached = OSAllocatedUnfairLock(initialState: false)
        for (client, service) in [("identifier \"other\"", nil), (nil, "identifier \"other\"")] as [(String?, String?)] {
            let harness = Harness(clientRequirement: client, serviceRequirement: service) { _, _ in
                if service != nil { wasReached.withLock { $0 = true } }
            }
            await #expect(throws: CodedError(.serviceCrashed)) {
                try await harness.client.perform(.check, timeout: .seconds(10))
            }
        }
        #expect(!wasReached.withLock { $0 })
    }
}

@Suite struct EventGateTests {
    private let trace = TraceContext.root()

    private func record(
        _ event: EventName = .stepFinished, _ component: LogComponent = .parser, level: LogLevel = .info,
        trace: TraceContext, date: Date = Date()
    ) throws -> Data {
        try LogRecord(
            timestamp: date, level: level, event: event, component: component, trace: trace,
            fields: LogFields(step: .serviceCheck, outcome: .ok),
            environment: LogEnvironment(appVersion: "1", osVersion: "1")).jsonLine()
    }

    @Test func acceptsOnlyOwnSteps() throws {
        let sink = MemorySink()
        let gate = ServiceEventGate(trace: trace, log: EventLog(sinks: [sink]))
        gate.receive(try record(trace: trace.child()))
        #expect(sink.records.map(\.event) == [.stepFinished])
        for forged in [
            try record(.checkCompleted, trace: trace.child()), try record(.stepFinished, .vault, trace: trace.child()),
            try record(level: .error, trace: trace.child()), try record(trace: .root().child()), try record(trace: trace),
            try record(trace: trace.child(), date: .distantPast), Data("{}".utf8),
            Data(repeating: 0x20, count: Wire.maximumMessageBytes + 1),
        ] { gate.receive(forged) }
        // Eight bad events, one notice.
        #expect(sink.records.map(\.event) == [.stepFinished, .serviceEventRejected])
    }

    @Test func floodIsLimited() throws {
        let sink = MemorySink()
        let gate = ServiceEventGate(trace: trace, log: EventLog(sinks: [sink]))
        for _ in 0..<(ServiceEventGate.maximumEvents * 3) { gate.receive(try record(trace: trace.child())) }
        #expect(sink.records.count == ServiceEventGate.maximumEvents + 1)
    }

    @Test func badMessagesAreRefused() throws {
        #expect(throws: CodedError(.serviceProtocolError)) { try Wire.request(Data("{}".utf8)) }
        #expect(throws: CodedError(.serviceProtocolError)) { try Wire.response(Data()) }
        let text = String(decoding: try Wire.encode(ServiceRequest(action: .check, trace: trace)), as: UTF8.self)
        #expect(throws: CodedError(.serviceProtocolError)) {
            try Wire.request(Data(text.replacing("\"version\":1", with: "\"version\":2").utf8))
        }
    }
}
