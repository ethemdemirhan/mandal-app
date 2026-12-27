import Core
import Foundation

/// Everything about a saved item except its full content. Kept in memory for lists and search.
public struct Record: Identifiable, Sendable, Codable, Equatable {
    /// Longer texts are searched and shown only up to here. Copying always uses the full text.
    public static let excerptLength = 20_000

    public let id: UUID
    public let kind: ItemKind
    /// When it was copied last.
    public internal(set) var date: Date
    public internal(set) var sourceApp: String?
    /// Start of the text. For pictures the text that was recognized in them.
    public let excerpt: String
    public let isExcerptComplete: Bool
    public let pictureWidth: Int?
    public let pictureHeight: Int?
    public var name = ""
    public var note = ""
    public var tags: [String] = []
    public var folder: UUID?
    public var isPinned = false
    /// Set when the user moved the card on its shelf. Takes the place of `date` there and nowhere else.
    public var position: Date?
    /// Set while the record is in the trash.
    public internal(set) var trashedAt: Date?
    /// Finds a second copy of the same content. Stored only sealed.
    let fingerprint: Data

    /// Cards stand on their shelf by this, highest first.
    public var order: Date { position ?? date }
    public var isKept: Bool { isPinned || !tags.isEmpty || folder != nil }

    init(_ item: CapturedItem, fingerprint: Data) {
        id = UUID()
        kind = item.kind
        date = item.date
        sourceApp = item.sourceApp
        excerpt = String(item.text.prefix(Self.excerptLength))
        isExcerptComplete = excerpt.utf8.count == item.text.utf8.count
        pictureWidth = item.picture?.width
        pictureHeight = item.picture?.height
        self.fingerprint = fingerprint
    }
}

public struct Folder: Identifiable, Sendable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var parent: UUID?

    public init(name: String, parent: UUID? = nil) {
        id = UUID()
        self.name = name
        self.parent = parent
    }
}
