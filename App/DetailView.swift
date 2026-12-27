import Core
import Localization
import Storage
import SwiftUI

/// Name, note, folder and tags of the selected record.
struct DetailView: View {
    let language: LanguageModel
    let library: LibraryModel
    let records: [Record]
    let folders: [(folder: Folder, depth: Int)]

    var body: some View {
        let text = language.text
        if records.count == 1, let record = records.first {
            // A new identity for each record saves what was typed for the last one and starts fresh.
            Editor(record: record, text: text, library: library, folders: folders).id(record.id)
        } else {
            Text(verbatim: records.isEmpty ? text(.detailNone) : text(.shelfSelected, "\(records.count)"))
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private struct Editor: View {
        let record: Record
        let text: Translator
        let library: LibraryModel
        let folders: [(folder: Folder, depth: Int)]
        @State private var name = ""
        @State private var note = ""
        @State private var tags = ""
        @State private var image: NSImage?
        @FocusState private var focus: Field?
        private enum Field { case name, note, tags }

        var body: some View {
            Form {
                Section {
                    if record.kind == .image {
                        if let image { Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 160).accessibilityHidden(true) }
                    } else { Text(verbatim: String(record.excerpt.prefix(1_000))).lineLimit(8).textSelection(.enabled) }
                }
                Section {
                    TextField(text(.libraryName), text: $name).focused($focus, equals: .name)
                    TextField(text(.detailTags), text: $tags, prompt: Text(verbatim: text(.detailTagsHint))).focused($focus, equals: .tags)
                    Picker(text(.detailFolder), selection: Binding { record.folder } set: { folder in change { $0.folder = folder } }) {
                        Text(verbatim: text(.folderNone)).tag(UUID?.none)
                        ForEach(folders, id: \.folder.id) { entry in
                            Text(verbatim: String(repeating: "    ", count: entry.depth) + entry.folder.name).tag(Optional(entry.folder.id))
                        }
                    }
                    TextField(text(.detailNote), text: $note, axis: .vertical).lineLimit(3...8).focused($focus, equals: .note)
                }
                Section {
                    LabeledContent(text(.libraryKind)) { Text(verbatim: text(record.kind.name)) }
                    LabeledContent(text(.libraryDate)) { Text(record.date, format: .dateTime.day().month().year().hour().minute()) }
                    if let app = record.sourceApp { LabeledContent(text(.libraryApp)) { Text(verbatim: AppNames.name(app) ?? app) } }
                    if let width = record.pictureWidth, let height = record.pictureHeight {
                        LabeledContent(text(.detailSize)) { Text(verbatim: "\(width) × \(height)") }
                    }
                }
            }
            .formStyle(.grouped)
            .disabled(record.trashedAt != nil)
            .onAppear(perform: load)
            .onChange(of: record) { if focus == nil { load() } }
            .onChange(of: focus) { save() }
            .onSubmit(save)
            .onDisappear(perform: save)
            .task { if record.kind == .image { image = await library.thumbnail(of: record.id) } }
        }

        private func load() {
            name = record.name
            note = record.note
            tags = record.tags.joined(separator: ", ")
        }

        private func save() {
            let tags = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard record.trashedAt == nil, name != record.name || note != record.note || tags != record.tags else { return }
            change { [name, note] in $0.name = name; $0.note = note; $0.tags = tags }
        }

        private func change(_ edit: @escaping @Sendable (inout Record) -> Void) {
            let ids: Set<UUID> = [record.id]
            Task { await library.change(undoing: ids) { try await $0.update(ids, edit) } }
        }
    }
}
