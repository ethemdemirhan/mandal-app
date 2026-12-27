import Core
import Foundation
import Observability

/// Messages are size-limited JSON. No object graphs cross the border.
@objc protocol ParserServiceXPC {
    func perform(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}

@objc protocol ServiceEventReceiverXPC {
    func receive(_ record: Data)
}

public enum ServiceAction: String, Sendable, Codable {
    /// Proves that the service starts, trusts the app and reports events.
    case check
}

public struct ServiceRequest: Sendable, Codable, Equatable {
    public let version: Int
    public let action: ServiceAction
    public let trace: TraceContext

    public init(action: ServiceAction, trace: TraceContext) {
        version = Wire.version
        self.action = action
        self.trace = trace
    }
}

struct ServiceResponse: Codable, Equatable {
    let version: Int
    var errorCode: ErrorCode?
    var wasCancelled = false
    /// The reply can overtake the last events, so the client waits for this many.
    var eventCount = 0

    init(errorCode: ErrorCode? = nil, wasCancelled: Bool = false) {
        version = Wire.version
        self.errorCode = errorCode
        self.wasCancelled = wasCancelled
    }
}

enum Wire {
    static let version = 1
    static let maximumMessageBytes = 16_384

    static func encode(_ value: some Encodable) throws -> Data {
        do { return try JSONEncoder().encode(value) } catch { throw CodedError(.serviceProtocolError) }
    }

    static func request(_ data: Data) throws -> ServiceRequest {
        let request: ServiceRequest = try decode(data)
        guard request.version == version else { throw CodedError(.serviceProtocolError) }
        return request
    }

    static func response(_ data: Data) throws -> ServiceResponse {
        let response: ServiceResponse = try decode(data)
        guard response.version == version else { throw CodedError(.serviceProtocolError) }
        return response
    }

    private static func decode<Value: Decodable>(_ data: Data) throws -> Value {
        guard data.count <= maximumMessageBytes else { throw CodedError(.serviceProtocolError) }
        do { return try JSONDecoder().decode(Value.self, from: data) } catch { throw CodedError(.serviceProtocolError) }
    }
}
