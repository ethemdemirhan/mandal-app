import AppKit
import Core
import Foundation
import Localization
import Shelves
import Storage

/// Actions on records that need a question first. Used by the shelves and the Library.
@MainActor
final class RecordActions {
    private let library: LibraryModel
    private let language: LanguageModel

    init(library: LibraryModel, language: LanguageModel) {
        self.library = library
        self.language = language
    }

    // MARK: Questions

    /// A small window with one text field. Nil when canceled or empty.
    func ask(_ title: TextKey, _ value: String = "") -> String? {
        let alert = NSAlert(), field = NSTextField(string: value)
        alert.messageText = language.text(title)
        field.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
        field.setAccessibilityLabel(alert.messageText)
        alert.accessoryView = field
        alert.addButton(withTitle: language.text(.actionSave))
        alert.addButton(withTitle: language.text(.actionCancel))
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let answer = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return answer.isEmpty ? nil : answer
    }

    func confirm(_ title: String, _ detail: TextKey, _ action: TextKey) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = language.text(detail)
        let button = alert.addButton(withTitle: language.text(action))
        button.hasDestructiveAction = true
        // Return must not delete anything for good.
        button.keyEquivalent = ""
        alert.addButton(withTitle: language.text(.actionCancel)).keyEquivalent = "\u{1B}"
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: Folders and tags

    func move(_ ids: Set<UUID>, to folder: UUID?) {
        Task { await library.change(undoing: ids) { try await $0.update(ids) { $0.folder = folder } } }
    }

    /// Creates a folder and, when there are `ids`, puts them into it.
    func newFolder(in parent: UUID? = nil, for ids: Set<UUID> = []) {
        guard let name = ask(.folderNew) else { return }
        let folder = Folder(name: name, parent: parent)
        Task {
            guard await library.change({ try await $0.save(folder) }) else { return }
            if !ids.isEmpty { move(ids, to: folder.id) }
        }
    }

    func rename(_ folder: Folder) {
        guard let name = ask(.folderRename, folder.name) else { return }
        var renamed = folder
        renamed.name = name
        Task { [renamed] in await library.change { try await $0.save(renamed) } }
    }

    func delete(_ folder: Folder) {
        guard confirm(language.text(.folderDeleteTitle, folder.name), .folderDeleteDetail, .actionDelete) else { return }
        Task { await library.change { try await $0.deleteFolder(folder.id) } }
    }

    func newTag(for ids: Set<UUID>) {
        guard let tag = ask(.tagNew) else { return }
        setTag(tag, true, on: ids)
    }

    func setTag(_ tag: String, _ isOn: Bool, on ids: Set<UUID>) {
        Task {
            await library.change(undoing: ids) {
                try await $0.update(ids) { record in
                    record.tags.removeAll { $0.lowercased() == tag.lowercased() }
                    if isOn { record.tags.append(tag) }
                }
            }
        }
    }

    // MARK: Trash

    func deleteForever(_ ids: Set<UUID>) {
        guard !ids.isEmpty, confirm(language.text(.trashDeleteTitle, "\(ids.count)"), .trashDeleteDetail, .actionDeleteForever) else { return }
        Task { await library.change { try await $0.deleteForever(ids) } }
    }

    // MARK: Export

    /// The one way readable content leaves the archive as files. The user picks the folder and is told that nothing is encrypted there.
    func export(_ records: [Record]) {
        guard !records.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = language.text(.exportMessage, "\(records.count)")
        panel.prompt = language.text(.actionExport)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let text = language.text
        let fallback = Dictionary(uniqueKeysWithValues: ItemKind.allCases.map { ($0, text($0.name)) })
        Task { await library.export(records, to: folder, fallback: fallback) }
    }
}

/// Names of apps for the interface.
@MainActor
enum AppNames {
    private static var known: [String: String?] = [:]

    /// Nil when the app is not installed.
    static func name(_ identifier: String) -> String? {
        if let name = known[identifier] { return name }
        var name: String?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) {
            let shown = FileManager.default.displayName(atPath: url.path)
            name = shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
        }
        known[identifier] = .some(name)
        return name
    }
}
