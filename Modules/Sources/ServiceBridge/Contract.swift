import Core
import Foundation
import Observability

/// Messages are size-limited JSON. No object graphs cross the border.
@objc protocol ParserServiceXPC {
    /// `payload` and the second reply value are raw bytes: copied content on the way in, pixels on the way out.
    func perform(_ request: Data, payload: Data, reply: @escaping @Sendable (Data, Data) -> Void)
}

@objc protocol ServiceEventReceiverXPC {
    func receive(_ record: Data)
}

public enum ServiceAction: String, Sendable, Codable {
    /// Proves that the service starts, trusts the app and reports events.
    case check
    /// Makes the system load its text recognition model. The first time takes minutes.
    case prepareReading
    /// Decodes a picture, draws it again and looks for text in it.
    case picture
    case richText
    case html

    var maximumPayloadBytes: Int {
        switch self {
        case .check, .prepareReading: 0
        case .picture: Limits.imageBytes
        case .richText, .html: Limits.richTextBytes
        }
    }
}

/// What the service found. The app checks every value again, because hostile content may have taken the service over.
public struct ServiceResult: Sendable, Equatable {
    public var text: String?
    public var picture: RawPicture?

    public init(text: String? = nil, picture: RawPicture? = nil) {
        self.text = text
        self.picture = picture
    }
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
    var text: String?
    var width: Int?
    var height: Int?
    /// The reply can overtake the last events, so the client waits for this many.
    var eventCount = 0

    init(result: ServiceResult) {
        version = Wire.version
        text = result.text
        width = result.picture?.width
        height = result.picture?.height
    }

    func result(payload: Data) throws -> ServiceResult {
        guard (text?.count ?? 0) <= Limits.recognizedCharacters else { throw CodedError(.serviceProtocolError) }
        guard let width, let height else {
            guard payload.isEmpty else { throw CodedError(.serviceProtocolError) }
            return ServiceResult(text: text)
        }
        guard let picture = RawPicture(width: width, height: height, pixels: payload) else {
            throw CodedError(.serviceProtocolError)
        }
        return ServiceResult(text: text, picture: picture)
    }

    init(errorCode: ErrorCode? = nil, wasCancelled: Bool = false) {
        version = Wire.version
        self.errorCode = errorCode
        self.wasCancelled = wasCancelled
    }
}

enum Wire {
    static let version = 1
    static let maximumMessageBytes = 16_384
    /// Room for the longest text with every character escaped.
    static let maximumResponseBytes = 4_000_000

    static func encode(_ value: some Encodable) throws -> Data {
        do { return try JSONEncoder().encode(value) } catch { throw CodedError(.serviceProtocolError) }
    }

    static func request(_ data: Data) throws -> ServiceRequest {
        let request: ServiceRequest = try decode(data, limit: maximumMessageBytes)
        guard request.version == version else { throw CodedError(.serviceProtocolError) }
        return request
    }

    static func response(_ data: Data) throws -> ServiceResponse {
        let response: ServiceResponse = try decode(data, limit: maximumResponseBytes)
        guard response.version == version else { throw CodedError(.serviceProtocolError) }
        return response
    }

    private static func decode<Value: Decodable>(_ data: Data, limit: Int) throws -> Value {
        guard data.count <= limit else { throw CodedError(.serviceProtocolError) }
        do { return try JSONDecoder().decode(Value.self, from: data) } catch { throw CodedError(.serviceProtocolError) }
    }
}
