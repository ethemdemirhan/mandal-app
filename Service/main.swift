import Foundation
import Observability
import Parsers
import PeerTrust
import ServiceBridge

let identifier = Bundle.main.bundleIdentifier ?? ""
let appIdentifier = String(identifier.prefix(max(0, identifier.count - ".parser".count)))
let host = ServiceHost(
    requirement: PeerRequirement.forPeer(identifier: appIdentifier) ?? "never",
    localSinks: [SystemLogSink(subsystem: identifier)]
) { request, payload, log in
    switch request.action {
    case .check:
        try await log.span(.serviceCheck, .parser) { try Task.checkCancellation() }
        return ServiceResult()
    case .prepareReading:
        try await log.span(.pictureRead, .parser) { try TextReader.prepare() }
        return ServiceResult()
    case .picture:
        let picture = try await log.span(.pictureDecode, .parser) { try PictureParser.decode(payload) }
        let text = try await log.span(.pictureRead, .parser) { try TextReader.read(picture) }
        return ServiceResult(text: text, picture: picture)
    case .richText:
        return ServiceResult(text: try await log.span(.richTextRead, .parser) { try FormattedText.plainText(rtf: payload) })
    case .html:
        return ServiceResult(text: try await log.span(.richTextRead, .parser) { try FormattedText.plainText(html: payload) })
    }
}
let listener = NSXPCListener.service()
listener.delegate = host
listener.resume()
