import Core
import Foundation
import Storage

/// What the Library shows and which records are selected. No interface code, so it can be tested.
public struct LibraryState: Sendable {
    public enum Section: Hashable, Sendable { case all, pinned, trash, folder(UUID), tag(String) }
    public enum Period: String, Sendable, CaseIterable { case any, today, week, month }

    public private(set) var visible: [Record] = []
    public private(set) var selection: Set<UUID> = []
    /// Where a range starts and the arrow keys continue.
    public private(set) var focus: UUID?
    public private(set) var folders: [Folder] = []
    /// Tags of all records outside the trash, sorted. Upper and lower case are the same tag.
    public private(set) var tags: [String] = []
    public private(set) var sourceApps: [String] = []

    public var section = Section.all { didSet { if section != oldValue { selection = []; focus = nil; rebuild() } } }
    /// Nil shows every kind.
    public var kind: ItemKind? { didSet { if kind != oldValue { rebuild() } } }
    public var period = Period.any { didSet { if period != oldValue { rebuild() } } }
    public var sourceApp: String? { didSet { if sourceApp != oldValue { rebuild() } } }
    public var query = ""
    /// Result of the search, 0 fits best. Nil shows everything.
    public var hits: [UUID: Int]? { didSet { if hits != oldValue { rebuild() } } }
    private var records: [Record] = []
    private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) { self.now = now }

    /// `records` must be sorted, newest first.
    public mutating func show(_ records: [Record], folders: [Folder]) {
        self.records = records
        self.folders = folders
        let live = records.filter { $0.trashedAt == nil }
        var names: [String: String] = [:]
        for tag in live.flatMap(\.tags) where names[Self.key(tag)] == nil { names[Self.key(tag)] = tag }
        tags = names.values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        sourceApps = Set(live.compactMap(\.sourceApp)).sorted()
        switch section {
        case .folder(let id) where !folders.contains { $0.id == id }: section = .all
        case .tag(let tag) where names[Self.key(tag)] == nil: section = .all
        default: break
        }
        if let app = sourceApp, !sourceApps.contains(app) { sourceApp = nil }
        rebuild()
    }

    private mutating func rebuild() {
        let start = earliest(), inside: Set<UUID>
        if case .folder(let id) = section { inside = descendants(of: id) } else { inside = [] }
        visible = records.ranked(by: hits).filter { record in
            guard (record.trashedAt != nil) == (section == .trash) else { return false }
            let isInSection = switch section {
            case .all, .trash: true
            case .pinned: record.isPinned
            case .folder: record.folder.map(inside.contains) ?? false
            case .tag(let tag): record.tags.contains { Self.key($0) == Self.key(tag) }
            }
            return isInSection && (kind == nil || record.kind == kind) && (sourceApp == nil || record.sourceApp == sourceApp)
                && (start == nil || record.date >= start ?? .distantPast)
        }
        selection.formIntersection(visible.map(\.id))
        if let id = focus, !selection.contains(id) { focus = visible.first { selection.contains($0.id) }?.id }
    }

    private static func key(_ tag: String) -> String { tag.lowercased() }

    private func earliest() -> Date? {
        switch period {
        case .any: nil
        case .today: Calendar.current.startOfDay(for: now())
        case .week: now().addingTimeInterval(-7 * 86_400)
        case .month: now().addingTimeInterval(-30 * 86_400)
        }
    }

    // MARK: Folders

    public func children(of parent: UUID?) -> [Folder] { folders.filter { $0.parent == parent } }

    /// The folder and everything inside it. Each folder is visited once, even if the data had a loop.
    private func descendants(of id: UUID) -> Set<UUID> {
        var found: Set<UUID> = [id], open = [id]
        while let next = open.popLast() {
            for child in children(of: next) where found.insert(child.id).inserted { open.append(child.id) }
        }
        return found
    }

    /// All folders in the order of a tree, with their depth.
    public var tree: [(folder: Folder, depth: Int)] {
        var result: [(folder: Folder, depth: Int)] = []
        var open = children(of: nil).reversed().map { (folder: $0, depth: 0) }
        while let next = open.popLast(), result.count < folders.count {
            result.append(next)
            open += children(of: next.folder.id).reversed().map { (folder: $0, depth: next.depth + 1) }
        }
        return result
    }

    // MARK: Selecting

    public var selected: [Record] { visible.filter { selection.contains($0.id) } }

    /// Used by lists that handle clicks and keys on their own.
    public mutating func select(_ ids: Set<UUID>) {
        selection = ids.intersection(visible.map(\.id))
        if focus.map(selection.contains) != true { focus = visible.first { selection.contains($0.id) }?.id }
    }

    public mutating func toggle(_ id: UUID) {
        guard visible.contains(where: { $0.id == id }) else { return }
        if selection.remove(id) == nil { selection.insert(id); focus = id } else if focus == id {
            focus = visible.first { selection.contains($0.id) }?.id
        }
    }

    public mutating func extend(to id: UUID) {
        guard let end = visible.firstIndex(where: { $0.id == id }) else { return }
        let start = focus.flatMap { id in visible.firstIndex { $0.id == id } } ?? end
        selection.formUnion(visible[min(start, end)...max(start, end)].map(\.id))
        focus = id
    }

    public mutating func selectAll() { select(Set(visible.map(\.id))) }

    /// Moves by `offset` places in the grid and stops at its ends.
    public mutating func move(by offset: Int) {
        guard !visible.isEmpty else { return }
        guard let old = focus.flatMap({ id in visible.firstIndex { $0.id == id } }) else { return select([visible[0].id]) }
        guard visible.indices.contains(old + offset) else { return }
        focus = visible[old + offset].id
        selection = [visible[old + offset].id]
    }
}
