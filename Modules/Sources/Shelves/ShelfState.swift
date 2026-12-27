import Core
import Foundation
import Storage

/// What the shelves show, which card has the focus and which cards are selected. No interface code, so it can be tested.
public struct ShelfState: Sendable {
    public enum Direction: Sendable { case left, right, up, down }

    /// Cards on one shelf. Older ones are found by typing.
    public static let maximumCards = 200

    /// Shelves from top to bottom. Empty ones are left out while searching.
    public private(set) var shelves: [(kind: ItemKind, records: [Record])] = []
    public private(set) var focus: UUID?
    /// Always contains the focused card, unless nothing is shown.
    public private(set) var selection: Set<UUID> = []
    public private(set) var query = ""
    private var records: [Record] = []
    private var kinds: [ItemKind] = [.image, .text, .link]

    public init() {}

    // MARK: Content

    /// `records` must be sorted, newest first. The focus stays on its card, or moves to the neighbor if the card is gone.
    public mutating func show(_ records: [Record], kinds: [ItemKind]) {
        self.records = records.filter { $0.trashedAt == nil }
        self.kinds = kinds
        rebuild()
    }

    public mutating func search(_ text: String) {
        guard text != query else { return }
        query = text
        focus = nil
        rebuild()
    }

    /// For a newly opened panel.
    public mutating func reset() {
        query = ""
        focus = nil
        selection = []
        rebuild()
    }

    private mutating func rebuild() {
        let oldPlace = focus.flatMap(place)
        let words = Self.words(query)
        let found = words.isEmpty ? records : records.filter { Self.matches($0, words) }
        shelves = kinds.compactMap { kind in
            let own = found.filter { $0.kind == kind }
            // Pinned cards come first and keep their order.
            let sorted = own.filter(\.isPinned) + own.filter { !$0.isPinned }
            return sorted.isEmpty && !words.isEmpty ? nil : (kind, Array(sorted.prefix(Self.maximumCards)))
        }
        if focus.flatMap(place) == nil {
            focus = nil
            if let oldPlace, shelves.indices.contains(oldPlace.shelf), !shelves[oldPlace.shelf].records.isEmpty {
                let cards = shelves[oldPlace.shelf].records
                focus = cards[min(oldPlace.card, cards.count - 1)].id
            } else { focus = newest() }
        }
        let shown = Set(shelves.flatMap { $0.records.map(\.id) })
        selection.formIntersection(shown)
        if let focus, !selection.contains(focus) { selection = [focus] }
    }

    static func words(_ query: String) -> [String] { query.split(whereSeparator: \.isWhitespace).map { folded(String($0)) } }

    /// Every word must appear somewhere in the text, name, note or tags.
    static func matches(_ record: Record, _ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let text = folded(([record.name, record.note, record.excerpt] + record.tags).joined(separator: "\n"))
        return words.allSatisfy(text.contains)
    }

    /// Turkish and English readers both find what they mean: I, ı, İ and i are the same letter here, and accents do not matter.
    static func folded(_ text: String) -> String {
        text.replacing("ı", with: "i").replacing("İ", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private func newest() -> UUID? {
        shelves.flatMap(\.records).max { $0.date < $1.date }?.id
    }

    private func place(_ id: UUID) -> (shelf: Int, card: Int)? {
        for (index, shelf) in shelves.enumerated() {
            if let card = shelf.records.firstIndex(where: { $0.id == id }) { return (index, card) }
        }
        return nil
    }

    // MARK: Moving

    /// Moves to the next card. Up and down skip empty shelves. `extending` keeps what is already selected.
    public mutating func move(_ direction: Direction, extending: Bool = false) {
        guard let focus, let (shelf, card) = place(focus) else { self.focus = newest(); selection = Set([self.focus].compactMap(\.self)); return }
        var target: UUID?
        switch direction {
        case .left: target = card > 0 ? shelves[shelf].records[card - 1].id : nil
        case .right: target = card + 1 < shelves[shelf].records.count ? shelves[shelf].records[card + 1].id : nil
        case .up: target = nearest(shelves[..<shelf].reversed(), card)
        case .down: target = nearest(Array(shelves[(shelf + 1)...]), card)
        }
        guard let target else { return }
        self.focus = target
        selection = extending ? selection.union([target]) : [target]
    }

    private func nearest(_ shelves: [(kind: ItemKind, records: [Record])], _ card: Int) -> UUID? {
        guard let cards = shelves.first(where: { !$0.records.isEmpty })?.records else { return nil }
        return cards[min(card, cards.count - 1)].id
    }

    // MARK: Selecting

    public mutating func select(_ id: UUID) {
        guard place(id) != nil else { return }
        focus = id
        selection = [id]
    }

    /// Command-click.
    public mutating func toggle(_ id: UUID) {
        guard place(id) != nil else { return }
        if selection.contains(id), selection.count > 1 {
            selection.remove(id)
            if focus == id { focus = shelves.flatMap(\.records).first { selection.contains($0.id) }?.id }
        } else {
            selection.insert(id)
            focus = id
        }
    }

    /// Shift-click: everything between the focus and the card, when both are on the same shelf.
    public mutating func extend(to id: UUID) {
        guard let end = place(id), let start = focus.flatMap(place), start.shelf == end.shelf else { return toggle(id) }
        let cards = shelves[end.shelf].records[min(start.card, end.card)...max(start.card, end.card)]
        selection.formUnion(cards.map(\.id))
        focus = id
    }

    /// All cards on the shelf that has the focus.
    public mutating func selectAll() {
        guard let place = focus.flatMap(place) else { return }
        selection = Set(shelves[place.shelf].records.map(\.id))
    }

    /// Selected cards in the order they are shown.
    public var selected: [Record] { shelves.flatMap(\.records).filter { selection.contains($0.id) } }
    public var focused: Record? { focus.flatMap { id in records.first { $0.id == id } } }
}
