#if DEBUG
import Core
import Foundation
import Storage

/// Debug builds only: made-up copies for pictures of the interface and for trying the app by hand.
enum Samples {
    static func add(to archive: Archive) async throws {
        let texts = [
            "Meeting moved to 14:30, bring the blue folder", "let total = items.reduce(0) { $0 + $1.price }\nreturn total",
            "Tasarım dosyası hazır, onay bekliyor", "A longer note that goes on for a while so that the card has to cut it somewhere near its lower edge. "
                + String(repeating: "More words follow here. ", count: 20), "ok", "one\ntwo\nthree",
        ]
        let links = ["https://example.com/page", "https://docs.example.org/guide/start?chapter=2", "https://example.net/" + String(repeating: "long-", count: 30)]
        var age = 0.0
        func item(_ kind: ItemKind, _ text: String, _ picture: RawPicture? = nil) -> CapturedItem {
            age += 60
            return CapturedItem(kind: kind, text: text, picture: picture, sourceApp: nil, date: Date(timeIntervalSinceNow: -age))
        }
        for text in texts { try await archive.add(item(.text, text)) }
        for link in links { try await archive.add(item(.link, link)) }
        for (index, size) in [(640, 400), (300, 700), (900, 120)].enumerated() {
            guard let picture = gradient(size.0, size.1, UInt8(index * 90)) else { continue }
            try await archive.add(item(.image, "sample picture \(index + 1)", picture))
        }
        let records = await archive.allRecords()
        if let pinned = records.last(where: { $0.kind == .text }) { try await archive.update([pinned.id]) { $0.isPinned = true } }
        let outer = Folder(name: "Projects"), inner = Folder(name: "Garden", parent: outer.id)
        try await archive.save(outer)
        try await archive.save(inner)
        if let link = records.first(where: { $0.kind == .link }) { try await archive.update([link.id]) { $0.folder = inner.id; $0.tags = ["Read later"] } }
    }

    /// 25 words each, like the search test.
    static func addMany(to archive: Archive) async throws {
        for index in 0..<10_000 {
            let text = (0..<25).map { "word\((index * 31 + $0 * 977) % 7_919)" }.joined(separator: " ")
            try await archive.add(CapturedItem(kind: .text, text: "\(index) \(text)", picture: nil, sourceApp: nil, date: Date(timeIntervalSinceNow: -Double(index))))
        }
    }

    private static func gradient(_ width: Int, _ height: Int, _ blue: UInt8) -> RawPicture? {
        var pixels = Data(capacity: width * height * 4)
        for y in 0..<height {
            for x in 0..<width { pixels.append(contentsOf: [UInt8(x * 255 / width), UInt8(y * 255 / height), blue, 255]) }
        }
        return RawPicture(width: width, height: height, pixels: pixels)
    }
}
#endif
