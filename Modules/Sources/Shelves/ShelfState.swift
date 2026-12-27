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
    /// What is typed. The search itself runs elsewhere and hands over `hits`.
    public var query = ""
    private var hits: [UUID: Int]?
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

    /// Result of a search, 0 fits best. Nil shows everything. The focus goes to the best card.
    public mutating func apply(_ hits: [UUID: Int]?) {
        guard hits != self.hits else { return }
        self.hits = hits
        focus = nil
        rebuild()
    }

    /// For a newly opened panel.
    public mutating func reset() {
        query = ""
        hits = nil
        focus = nil
        selection = []
        rebuild()
    }

    private mutating func rebuild() {
        let oldPlace = focus.flatMap(place)
        let found = records.ranked(by: hits)
        shelves = kinds.compactMap { kind in
            let own = found.filter { $0.kind == kind }
            // Pinned cards come first, except in a search, where the best match does.
            let sorted = hits == nil ? own.filter(\.isPinned) + own.filter { !$0.isPinned } : own
            return sorted.isEmpty && hits != nil ? nil : (kind, Array(sorted.prefix(Self.maximumCards)))
        }
        if focus.flatMap(place) == nil {
            focus = nil
            if let oldPlace, shelves.indices.contains(oldPlace.shelf), !shelves[oldPlace.shelf].records.isEmpty {
                let cards = shelves[oldPlace.shelf].records
                focus = cards[min(oldPlace.card, cards.count - 1)].id
            } else { focus = first() }
        }
        let shown = Set(shelves.flatMap { $0.records.map(\.id) })
        selection.formIntersection(shown)
        if let focus, !selection.contains(focus) { selection = [focus] }
    }

    private func first() -> UUID? {
        let cards = shelves.flatMap(\.records)
        guard let hits else { return cards.max { $0.date < $1.date }?.id }
        return cards.min { (hits[$0.id] ?? .max, $1.date) < (hits[$1.id] ?? .max, $0.date) }?.id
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
        guard let focus, let (shelf, card) = place(focus) else { self.focus = first(); selection = Set([self.focus].compactMap(\.self)); return }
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

extension [Record] {
    /// Only the hits, best first. Equal ones keep their order. Without a search nothing changes.
    func ranked(by hits: [UUID: Int]?) -> [Record] {
        guard let hits else { return self }
        return enumerated().compactMap { index, record in hits[record.id].map { (rank: $0, index: index, record: record) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.record)
    }
}
