import Core
import Foundation
import Observability
import os

/// Sends service events to the app, which owns the log file.
private final class ForwardingSink: LogSink {
    private let state: OSAllocatedUnfairLock<(receiver: (any ServiceEventReceiverXPC)?, sent: Int)>

    init(_ receiver: (any ServiceEventReceiverXPC)?) { state = OSAllocatedUnfairLock(uncheckedState: (receiver, 0)) }

    var sentCount: Int { state.withLockUnchecked { $0.sent } }

    func write(_ record: LogRecord) -> Bool {
        let line: Data
        do { line = try record.jsonLine() } catch { return false }
        return state.withLockUnchecked { state in
            guard let receiver = state.receiver else { return false }
            receiver.receive(line)
            state.sent += 1
            return true
        }
    }
}

/// Service side of the XPC border.
public final class ServiceHost: NSObject, NSXPCListenerDelegate, Sendable {
    public typealias Handler = @Sendable (ServiceRequest, Data, EventLog) async throws -> ServiceResult

    private let requirement: String?
    private let localSinks: [any LogSink]
    private let handler: Handler

    /// `requirement` must be nil only in tests. It is set per connection,
    /// because macOS crashes when it is set on the listener of an XPC service.
    public init(requirement: String?, localSinks: [any LogSink], handler: @escaping Handler) {
        self.requirement = requirement
        self.localSinks = localSinks
        self.handler = handler
    }

    public func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        if let requirement { connection.setCodeSigningRequirement(requirement) }
        connection.exportedInterface = NSXPCInterface(with: ParserServiceXPC.self)
        connection.remoteObjectInterface = NSXPCInterface(with: ServiceEventReceiverXPC.self)
        let sink = ForwardingSink(connection.remoteObjectProxy as? any ServiceEventReceiverXPC)
        let endpoint = Endpoint(
            log: EventLog(sinks: localSinks + [sink]), sentCount: { sink.sentCount }, handler: handler)
        connection.exportedObject = endpoint
        connection.invalidationHandler = { endpoint.cancel() }
        connection.resume()
        return true
    }
}

private final class Endpoint: NSObject, ParserServiceXPC, Sendable {
    private let log: EventLog
    private let sentCount: @Sendable () -> Int
    private let handler: ServiceHost.Handler
    private let tasks = OSAllocatedUnfairLock(initialState: [Task<Void, Never>]())

    init(log: EventLog, sentCount: @escaping @Sendable () -> Int, handler: @escaping ServiceHost.Handler) {
        self.log = log
        self.sentCount = sentCount
        self.handler = handler
    }

    func cancel() { for task in tasks.withLock({ $0 }) { task.cancel() } }

    func perform(_ request: Data, payload: Data, reply: @escaping @Sendable (Data, Data) -> Void) {
        let task = Task { [self] in
            let (response, pixels) = await respond(to: request, payload)
            reply(response, pixels)
        }
        tasks.withLock { $0.append(task) }
    }

    private func respond(to message: Data, _ payload: Data) async -> (Data, Data) {
        var response = ServiceResponse()
        var pixels = Data()
        do {
            let request = try Wire.request(message)
            guard payload.count <= request.action.maximumPayloadBytes else { throw CodedError(.contentTooLarge) }
            let result = try await TraceContext.$current.withValue(request.trace) { try await handler(request, payload, log) }
            response = ServiceResponse(result: result)
            pixels = result.picture?.pixels ?? Data()
        } catch is CancellationError {
            response = ServiceResponse(wasCancelled: true)
        } catch {
            response = ServiceResponse(errorCode: (error as? CodedError)?.code ?? .internalError)
        }
        response.eventCount = sentCount()
        // An empty reply is read as SERVICE_PROTOCOL_ERROR by the client.
        do { return (try Wire.encode(response), pixels) } catch { return (Data(), Data()) }
    }
}
