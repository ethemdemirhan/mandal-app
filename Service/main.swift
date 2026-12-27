import Foundation
import Observability
import PeerTrust
import ServiceBridge

let identifier = Bundle.main.bundleIdentifier ?? ""
let appIdentifier = String(identifier.prefix(max(0, identifier.count - ".parser".count)))
let host = ServiceHost(
    requirement: PeerRequirement.forPeer(identifier: appIdentifier) ?? "never",
    localSinks: [SystemLogSink(subsystem: identifier)]
) { request, log in
    switch request.action {
    case .check: try await log.span(.serviceCheck, .parser) { try Task.checkCancellation() }
    }
}
let listener = NSXPCListener.service()
listener.delegate = host
listener.resume()
