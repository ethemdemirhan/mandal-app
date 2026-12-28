import AppKit
import Core
import Localization
import Shelves
import Storage
import SwiftUI

/// State of the Library window.
@MainActor
@Observable
final class LibraryWindowModel {
    var state = LibraryState()
    var isList = false

    func show(_ library: LibraryModel) { state.show(library.records, folders: library.folders) }
}

struct LibraryView: View {
    let language: LanguageModel
    let library: LibraryModel
    @Bindable var model: LibraryWindowModel
    let actions: RecordActions
    let preferences: PreferencesModel
    let results: SearchModel
    let edit: (Record) -> Void
    @FocusState private var isGridFocused: Bool

    var body: some View {
        let text = language.text
        NavigationSplitView {
            sidebar(text).navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } detail: {
            HSplitView {
                VStack(spacing: 0) {
                    bar(text).padding(10)
                    Divider()
                    if let message = text(results.error) { Label(message, systemImage: "exclamationmark.triangle").padding(8) }
                    if let error = library.lastError {
                        Label(text.explanation(error), systemImage: "exclamationmark.triangle").padding(8)
                    }
                    content(text).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minWidth: 460)
                DetailView(language: language, library: library, records: model.state.selected, folders: model.state.tree)
                    .frame(minWidth: 230, idealWidth: 260, maxWidth: 360)
            }
        }
        .frame(minWidth: 900, minHeight: 480)
        .environment(\.locale, language.selection.locale)
        .onChange(of: library.version, initial: true) {
            model.show(library)
            results.repeatSearch()
        }
        .onChange(of: model.state.query) { results.search(model.state.query) }
        .onChange(of: results.hits) { model.state.hits = results.hits }
    }

    // MARK: Sidebar

    private func sidebar(_ text: Translator) -> some View {
        List(selection: Binding<LibraryState.Section?> { model.state.section } set: { if let section = $0 { model.state.section = section } }) {
            Label(text(.libraryAll), systemImage: "tray.full").tag(LibraryState.Section.all)
            Label(text(.libraryPinned), systemImage: "pin").tag(LibraryState.Section.pinned)
            Label(text(.libraryTrash), systemImage: "trash").tag(LibraryState.Section.trash)
            Section(text(.libraryFolders)) {
                ForEach(model.state.tree, id: \.folder.id) { entry in
                    Label { Text(verbatim: entry.folder.name) } icon: { Image(systemName: "folder") }
                        .padding(.leading, CGFloat(min(entry.depth, 8)) * 14)
                        .tag(LibraryState.Section.folder(entry.folder.id))
                        .contextMenu {
                            Button(text(.folderNewInside)) { actions.newFolder(in: entry.folder.id) }
                            Button(text(.folderRename)) { actions.rename(entry.folder) }
                            Button(text(.folderDelete)) { actions.delete(entry.folder) }
                        }
                }
                Button { actions.newFolder() } label: { Label(text(.folderNew), systemImage: "plus") }.buttonStyle(.borderless)
            }
            if !model.state.tags.isEmpty {
                Section(text(.libraryTags)) {
                    ForEach(model.state.tags, id: \.self) { tag in
                        Label { Text(verbatim: tag) } icon: { Image(systemName: "tag") }.tag(LibraryState.Section.tag(tag))
                    }
                }
            }
        }
    }

    // MARK: Filters

    private func bar(_ text: Translator) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TextField(text(.librarySearch), text: $model.state.query).textFieldStyle(.roundedBorder)
                SearchModePicker(text: text, preferences: preferences, results: results)
            }
            filters(text)
        }
        .labelsHidden()
    }

    private func filters(_ text: Translator) -> some View {
        HStack(spacing: 8) {
            Picker(text(.libraryKind), selection: $model.state.kind) {
                Text(verbatim: text(.libraryAnyKind)).tag(ItemKind?.none)
                ForEach(ItemKind.shelfOrder, id: \.self) { Text(verbatim: text($0.shelfName)).tag(Optional($0)) }
            }
            Picker(text(.libraryPeriod), selection: $model.state.period) {
                ForEach(LibraryState.Period.allCases, id: \.self) { Text(verbatim: text($0.name)).tag($0) }
            }
            Picker(text(.libraryApp), selection: $model.state.sourceApp) {
                Text(verbatim: text(.libraryAnyApp)).tag(String?.none)
                ForEach(model.state.sourceApps, id: \.self) { Text(verbatim: AppNames.name($0) ?? $0).tag(Optional($0)) }
            }
            Picker(text(.libraryLayout), selection: $model.isList) {
                Image(systemName: "square.grid.2x2").accessibilityLabel(text(.libraryGrid)).tag(false)
                Image(systemName: "list.bullet").accessibilityLabel(text(.libraryList)).tag(true)
            }
            .pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
            Menu { menu(text, model.state.selected) } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(text(.actionsMore)).fixedSize()
        }
    }

    // MARK: Records

    @ViewBuilder private func content(_ text: Translator) -> some View {
        if model.state.visible.isEmpty {
            Text(verbatim: text(library.records.isEmpty ? .shelfEmpty : .shelfNoResults)).foregroundStyle(.secondary)
        } else if model.isList { list(text) } else { grid(text) }
    }

    private func list(_ text: Translator) -> some View {
        Table(model.state.visible, selection: Binding { model.state.selection } set: { model.state.select($0) }) {
            TableColumn(Text(verbatim: text(.libraryName))) { record in
                HStack {
                    Image(systemName: record.kind.symbol).accessibilityLabel(text(record.kind.name))
                    Text(verbatim: record.title).lineLimit(1)
                    if record.isPinned { Image(systemName: "pin.fill").accessibilityLabel(text(.shelfPinned)) }
                }
            }
            .width(min: 180)
            TableColumn(Text(verbatim: text(.libraryApp))) { Text(verbatim: $0.sourceApp.map { AppNames.name($0) ?? $0 } ?? "") }.width(min: 70, ideal: 90)
            TableColumn(Text(verbatim: text(.libraryDate))) { Text($0.date, format: .dateTime.day().month().hour().minute()) }.width(min: 90, ideal: 110)
            TableColumn(Text(verbatim: text(.libraryTags))) { Text(verbatim: $0.tags.joined(separator: ", ")).lineLimit(1) }.width(min: 50, ideal: 80)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in menu(text, model.state.visible.filter { ids.contains($0.id) }) } primaryAction: { ids in
            copy(model.state.visible.filter { ids.contains($0.id) })
        }
        .onDeleteCommand { delete(model.state.selected) }
        .onCommand(#selector(NSText.copy(_:))) { copy(model.state.selected) }
        .onCommand(.undoCommand) { undo() }
    }

    private func grid(_ text: Translator) -> some View {
        GeometryReader { area in
            let columns = max(1, Int((area.size.width - 20 + 10) / (CardView.size.width + 10)))
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(CardView.size.width), spacing: 10), count: columns), alignment: .leading, spacing: 10) {
                        ForEach(model.state.visible) { record in
                            CardView(record: record, language: language, library: library, isFocused: model.state.focus == record.id,
                                     isSelected: model.state.selection.contains(record.id))
                                .overlay {
                                    CardArea(
                                        kind: record.kind, id: record.id, click: { if $0 == 2 { copy([record]) } else { clicked(record.id) } },
                                        drag: { library.dragged(model.state.selection.contains(record.id) ? model.state.selected : [record], text) })
                                }
                                .contextMenu { menu(text, model.state.selection.contains(record.id) ? model.state.selected : [record]) }
                                .accessibilityAction { model.state.select([record.id]) }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: model.state.focus) { _, focus in if let focus { proxy.scrollTo(focus) } }
            }
            .focusable()
            .focusEffectDisabled()
            .focused($isGridFocused)
            .onMoveCommand { direction in
                switch direction {
                case .left: model.state.move(by: -1)
                case .right: model.state.move(by: 1)
                case .up: model.state.move(by: -columns)
                case .down: model.state.move(by: columns)
                @unknown default: break
                }
            }
            .onDeleteCommand { delete(model.state.selected) }
            .onCommand(#selector(NSText.copy(_:))) { copy(model.state.selected) }
            .onCommand(#selector(NSText.selectAll(_:))) { model.state.selectAll() }
            .onCommand(.undoCommand) { undo() }
        }
    }

    private func clicked(_ id: UUID) {
        isGridFocused = true
        let flags = NSApp.currentEvent?.modifierFlags ?? []
        if flags.contains(.command) { model.state.toggle(id) } else if flags.contains(.shift) { model.state.extend(to: id) } else {
            model.state.select([id])
        }
    }

    // MARK: Actions

    private func copy(_ records: [Record]) { Task { _ = await library.copy(records) } }
    private func undo() { Task { await library.undo() } }

    private func delete(_ records: [Record]) {
        let ids = Set(records.map(\.id))
        guard !ids.isEmpty else { return }
        if model.state.section == .trash { actions.deleteForever(ids) } else { Task { await library.trash(ids) } }
    }

    /// Every action by name, so nothing depends on knowing a shortcut.
    @ViewBuilder private func menu(_ text: Translator, _ records: [Record]) -> some View {
        let ids = Set(records.map(\.id))
        if model.state.section == .trash {
            Button(text(.actionRestore)) { Task { await library.change(undoing: ids) { try await $0.restore(ids) } } }.disabled(ids.isEmpty)
            Button(text(.actionDeleteForever)) { actions.deleteForever(ids) }.disabled(ids.isEmpty)
            Divider()
            Button(text(.trashEmpty)) { actions.deleteForever(Set(library.records.filter { $0.trashedAt != nil }.map(\.id))) }
        } else {
            Group {
                Button(text(.actionCopy)) { copy(records) }
                Button(text(!records.isEmpty && records.allSatisfy(\.isPinned) ? .actionUnpin : .actionPin)) { Task { await library.togglePin(records) } }
                Menu(text(.actionMove)) {
                    Button(text(.folderNone)) { actions.move(ids, to: nil) }
                    ForEach(model.state.tree, id: \.folder.id) { entry in
                        Button { actions.move(ids, to: entry.folder.id) } label: { Text(verbatim: String(repeating: "    ", count: entry.depth) + entry.folder.name) }
                    }
                    Divider()
                    Button(text(.folderNew)) { actions.newFolder(for: ids) }
                }
                Menu(text(.libraryTags)) {
                    ForEach(model.state.tags, id: \.self) { tag in
                        Toggle(isOn: Binding { records.allSatisfy { $0.has(tag) } } set: { actions.setTag(tag, $0, on: ids) }) { Text(verbatim: tag) }
                    }
                    Divider()
                    Button(text(.tagNew)) { actions.newTag(for: ids) }
                }
                if records.count == 1, let record = records.first, record.kind == .image { Button(text(.actionMarkUp)) { edit(record) } }
                Button(text(.actionExportFiles)) { actions.export(records) }
                Button(text(.actionDelete)) { delete(records) }
            }
            .disabled(ids.isEmpty)
        }
        Divider()
        Button(text(.actionUndo)) { undo() }.disabled(!library.canUndo)
    }
}

extension Record {
    /// First line of what identifies the record.
    var title: String { name.isEmpty ? String(excerpt.prefix(200)).split(whereSeparator: \.isNewline).first.map(String.init) ?? "" : name }
    func has(_ tag: String) -> Bool { tags.contains { $0.lowercased() == tag.lowercased() } }
}

extension ItemKind {
    var symbol: String { switch self { case .text: "text.alignleft"; case .link: "link"; case .image: "photo" } }
}

extension LibraryState.Period {
    var name: TextKey { switch self { case .any: .periodAny; case .today: .periodToday; case .week: .periodWeek; case .month: .periodMonth } }
}

