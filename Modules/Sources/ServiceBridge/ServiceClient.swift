import Core
import Foundation
import Observability
import os

/// Resumes a continuation once, whichever of reply, crash, timeout or cancellation comes first.
private final class OneShot<Value: Sendable>: Sendable {
    private struct State {
        var continuation: CheckedContinuation<Value, any Error>?
        var early: Result<Value, any Error>?
        var isDone = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func attach(_ continuation: CheckedContinuation<Value, any Error>) {
        let early = state.withLock { state -> Result<Value, any Error>? in
            if state.early == nil { state.continuation = continuation }
            return state.early
        }
        if let early { continuation.resume(with: early) }
    }

    func finish(_ result: Result<Value, any Error>) {
        let continuation = state.withLock { state -> CheckedContinuation<Value, any Error>? in
            guard !state.isDone else { return nil }
            state.isDone = true
            if state.continuation == nil { state.early = result }
            defer { state.continuation = nil }
            return state.continuation
        }
        continuation?.resume(with: result)
    }
}

/// App side of the XPC border. Uses one connection per request.
public final class ServiceClient: Sendable {
    private let makeConnection: @Sendable () -> NSXPCConnection
    private let requirement: String?
    private let log: EventLog

    /// `requirement` must be nil only in tests, which use an in-process listener.
    public init(requirement: String?, log: EventLog, makeConnection: @escaping @Sendable () -> NSXPCConnection) {
        self.requirement = requirement
        self.log = log
        self.makeConnection = makeConnection
    }

    @discardableResult
    public func perform(_ action: ServiceAction, payload: Data = Data(), timeout: Duration) async throws -> ServiceResult {
        guard payload.count <= action.maximumPayloadBytes else { throw CodedError(.contentTooLarge) }
        return try await log.span(.serviceRequest, .serviceClient) {
            let trace = TraceContext.current ?? .root()
            return try await self.send(ServiceRequest(action: action, trace: trace), payload: payload, timeout: timeout)
        }
    }

    private func send(_ request: ServiceRequest, payload: Data, timeout: Duration) async throws -> ServiceResult {
        try Task.checkCancellation()
        let message = try Wire.encode(request)
        let gate = ServiceEventGate(trace: request.trace, log: log)
        let reply = OneShot<(Data, Data)>()

        let connection = makeConnection()
        if let requirement { connection.setCodeSigningRequirement(requirement) }
        connection.remoteObjectInterface = NSXPCInterface(with: ParserServiceXPC.self)
        connection.exportedInterface = NSXPCInterface(with: ServiceEventReceiverXPC.self)
        connection.exportedObject = gate
        let stopped: @Sendable () -> Void = { reply.finish(.failure(CodedError(.serviceCrashed))) }
        connection.interruptionHandler = stopped
        connection.invalidationHandler = stopped
        connection.resume()
        // Closing the connection cancels the request.
        defer { connection.invalidate() }

        let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable _ in stopped() }
        guard let service = proxy as? any ParserServiceXPC else { throw CodedError(.serviceProtocolError) }
        service.perform(message, payload: payload) { @Sendable in reply.finish(.success(($0, $1))) }

        let timer = Task {
            do { try await Task.sleep(for: timeout) } catch { return }
            reply.finish(.failure(CodedError(.serviceTimeout)))
        }
        defer { timer.cancel() }

        let answer = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { reply.attach($0) }
        } onCancel: {
            reply.finish(.failure(CancellationError()))
        }
        let response = try Wire.response(answer.0)
        await gate.waitForEvents(response.eventCount)
        if response.wasCancelled { throw CancellationError() }
        if let code = response.errorCode { throw CodedError(code) }
        return try response.result(payload: answer.1)
    }
}
