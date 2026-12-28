import AppKit
import Core
import Localization
import Search
import Shelves
import Storage
import SwiftUI

struct ShelvesView: View {
    let language: LanguageModel
    let library: LibraryModel
    let preferences: PreferencesModel
    let model: ShelfModel
    let results: SearchModel
    let copy: () -> Void
    let search: (String) -> Void
    let menu: () -> Void
    let cardMenu: (UUID) -> Void
    let leave: () -> Void
    @FocusState private var isSearching: Bool
    @Environment(\.accessibilityReduceTransparency) private var isReducing
    /// Only the lines and the cards are in front of the desktop.
    private var isClear: Bool { preferences.hasClearShelves && !isReducing }

    var body: some View {
        let text = language.text
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField(text(.shelfSearch), text: Binding { model.state.query } set: { search($0) })
                    .textFieldStyle(.plain).font(.title3).focused($isSearching)
                SearchModePicker(text: text, preferences: preferences, results: results)
                if model.state.selection.count > 1 {
                    Text(verbatim: text(.shelfSelected, "\(model.state.selection.count)")).foregroundStyle(.secondary)
                }
                Button(action: menu) { Image(systemName: "ellipsis.circle") }.buttonStyle(.borderless).accessibilityLabel(text(.actionsMore))
            }
            .modifier(Plate(isOn: isClear))
            ZStack {
                shelves(text).opacity(model.preview == nil ? 1 : 0).accessibilityHidden(model.preview != nil)
                if let preview = model.preview { large(preview).background(isClear ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 14)) }
            }
            .frame(maxHeight: .infinity)
            if let message = text(results.error) { Label(message, systemImage: "exclamationmark.triangle").modifier(Plate(isOn: isClear)) }
            if let error = library.lastError { Label(text.explanation(error), systemImage: "exclamationmark.triangle").modifier(Plate(isOn: isClear)) }
            Text(verbatim: text(.shelfHint)).font(.callout).foregroundStyle(.secondary).modifier(Plate(isOn: isClear))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .padding(model.insets)
        // Behind everything, so that clicks on the search field and the cards do not count.
        .background {
            Rectangle().fill(isClear ? AnyShapeStyle(.clear) : AnyShapeStyle(.regularMaterial)).contentShape(Rectangle()).onTapGesture(perform: leave)
        }
        .onAppear { isSearching = true }
        .environment(\.locale, language.selection.locale)
    }

    @ViewBuilder private func shelves(_ text: Translator) -> some View {
        if model.state.shelves.isEmpty {
            Text(verbatim: text(.shelfNoResults)).foregroundStyle(.secondary).modifier(Plate(isOn: isClear)).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { area in
                let card = cardSize(in: area.size.height)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.state.shelves, id: \.kind) { shelf in
                        Text(verbatim: text(shelf.kind.shelfName)).font(.headline).modifier(Plate(isOn: isClear)).accessibilityAddTraits(.isHeader)
                        if shelf.records.isEmpty {
                            Text(verbatim: text(.shelfEmpty)).foregroundStyle(.secondary).modifier(Plate(isOn: isClear)).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                        } else { row(shelf.records, card, area.size.width) }
                        Spacer(minLength: 0)
                }
            }
            }
        }
    }

    /// The cards grow until the shelves fill the screen.
    private func cardSize(in height: CGFloat) -> CGSize {
        let full = model.state.shelves.filter { !$0.records.isEmpty }.count, empty = model.state.shelves.count - full
        // Title, line and gaps of a shelf.
        let rest = (height - CGFloat(empty) * 120) / CGFloat(max(1, full)) - 58 - ClothesLine.headroom
        let result = min(max(rest, 90), 240)
        return CGSize(width: result * CardView.size.width / CardView.size.height, height: result)
    }

    private func row(_ records: [Record], _ card: CGSize, _ width: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(records) { record in
                        Hanging(isPinned: record.isPinned, opening: model.opening, startsLeft: record.id.uuid.0.isMultiple(of: 2)) {
                            CardView(record: record, language: language, library: library, isFocused: model.state.focus == record.id,
                                     isSelected: model.state.selection.contains(record.id), size: card)
                        }
                            .overlay { mouse(record) }
                            .accessibilityAction { model.state.select(record.id); copy() }
                            .accessibilityAction(named: Text(verbatim: language.text(.actionsMore))) { cardMenu(record.id) }
                    }
                }
                .padding(3)
                .frame(minWidth: width, alignment: .leading)
                // The empty end of a line. A click on a card arrives here too.
                .contentShape(Rectangle())
                .onTapGesture { if !CardArea.Area.isUnderPointer { leave() } }
            }
            .frame(height: card.height + 8 + ClothesLine.headroom)
            .background(alignment: .top) { RopeView().offset(y: ClothesLine.ropeY) }
            .onChange(of: model.state.focus) { _, focus in
                if let focus, records.contains(where: { $0.id == focus }) { proxy.scrollTo(focus) }
            }
        }
    }

    /// Reaches half into the gaps, so that there is no dead place between two cards.
    private func mouse(_ record: Record) -> some View {
        CardArea(
            kind: record.kind, id: record.id, click: { _ in clicked(record.id) }, menu: { cardMenu(record.id) },
            drag: { library.dragged(model.state.selection.contains(record.id) ? model.state.selected : [record], language.text) },
            drop: model.state.query.isEmpty ? { ids, isBehind in
                let positions = model.state.positions(moving: ids, beside: record.id, after: isBehind)
                if !positions.isEmpty { Task { await library.arrange(positions) } }
            } : nil,
            coversScreen: true
        ).padding(.horizontal, -5).accessibilityHidden(true)
    }

    /// A plain click copies. With ⌘ or ⇧ it selects.
    private func clicked(_ id: UUID) {
        // The keys at the moment of the click, not the ones held by now.
        let flags = NSApp.currentEvent?.modifierFlags ?? NSEvent.modifierFlags
        if flags.contains(.command) { model.state.toggle(id) } else if flags.contains(.shift) { model.state.extend(to: id) } else {
            model.state.select(id)
            copy()
        }
    }

    @ViewBuilder private func large(_ preview: ShelfModel.Preview) -> some View {
        switch preview {
        case .text(let text):
            ScrollView { Text(verbatim: String(text.prefix(100_000))).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
        case .picture(let image): Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// A small ground of its own for text that would otherwise stand on the desktop picture.
private struct Plate: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        content.padding(.horizontal, isOn ? 10 : 0).padding(.vertical, isOn ? 5 : 0)
            .background(isOn ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct CardView: View {
    static let size = CGSize(width: 176, height: 118)
    let record: Record
    let language: LanguageModel
    let library: LibraryModel
    let isFocused: Bool
    let isSelected: Bool
    var size = Self.size
    @State private var image: NSImage?

    var body: some View {
        content
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(.background, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(isSelected ? Color.accentColor : .primary.opacity(0.12), lineWidth: isFocused ? 3 : isSelected ? 2 : 1) }
            .overlay(alignment: .topTrailing) {
                if record.isPinned { Image(systemName: "pin.fill").font(.caption).padding(6).accessibilityHidden(true) }
            }
            .contentShape(shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.label(record, language.text))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10) }

    @ViewBuilder private var content: some View {
        if record.kind == .image {
            Group {
                if let image { Image(nsImage: image).resizable().scaledToFit() } else { Color.clear }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: record.id) { image = await library.thumbnail(of: record.id) }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if !record.name.isEmpty { Text(verbatim: record.name).font(.callout.bold()).lineLimit(1) }
                if record.kind == .link { Text(verbatim: host).font(.callout.bold()).lineLimit(1) }
                Text(verbatim: String(record.excerpt.prefix(300))).font(.callout).lineLimit(max(1, Int((size.height - 22) / 16) - (record.kind == .link ? 3 : 0)))
            }
            .padding(10)
            .padding(.top, 3)
            .padding(.trailing, record.isPinned ? 10 : 0)
        }
    }

    /// The real host, so a long address cannot hide where it leads.
    private var host: String { URLComponents(string: record.excerpt)?.host ?? "" }

    /// The name of a card for the accessibility tools of macOS.
    static func label(_ record: Record, _ text: Translator) -> String {
        let start = record.name.isEmpty ? String(record.excerpt.prefix(200)) : record.name
        let main = record.kind == .image ? text(.shelfPictureOf, start) : "\(text(record.kind.name)), \(start)"
        return record.isPinned ? "\(text(.shelfPinned)), \(main)" : main
    }
}

struct SearchModePicker: View {
    let text: Translator
    @Bindable var preferences: PreferencesModel
    let results: SearchModel

    var body: some View {
        Picker(text(.searchMode), selection: $preferences.searchMode) {
            ForEach(SearchMode.allCases, id: \.self) { Text(verbatim: text($0.name)).tag($0) }
        }
        .labelsHidden().fixedSize()
        .onChange(of: preferences.searchMode) { results.repeatSearch() }
    }
}

extension SearchMode {
    var name: TextKey { switch self { case .fuzzy: .searchFuzzy; case .exact: .searchExact; case .regex: .searchRegex } }
}

extension Translator {
    /// While an expression is being typed it is often not valid yet.
    func callAsFunction(_ searchError: ErrorCode?) -> String? { searchError.map { $0 == .ruleInvalid ? self(.searchInvalid) : explanation($0) } }
}
