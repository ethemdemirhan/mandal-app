import AppKit
import Capture
import Core
import Localization
import Markup
import Storage
import SwiftUI

/// Draws on one picture. The result becomes a new record; the original stays as it is.
@MainActor
@Observable
final class EditorModel {
    enum Tool: String, CaseIterable { case arrow, box, pen, text, cover, crop }

    let picture: RawPicture
    let image: NSImage
    var markup: Markup
    var tool = Tool.arrow
    var color = Mark.Color.red
    /// What is being drawn at this moment.
    var draft: [CGPoint] = []
    private(set) var isSaving = false
    private(set) var problem: CaptureController.Notice?
    private(set) var isSaved = false
    @ObservationIgnored private let capture: CaptureController

    init(picture: RawPicture, capture: CaptureController) throws {
        self.picture = picture
        self.capture = capture
        image = NSImage(cgImage: try picture.image(), size: NSSize(width: picture.width, height: picture.height))
        markup = Markup(size: CGSize(width: picture.width, height: picture.height))
    }

    /// The mark that the current drag would make.
    var draftMark: Mark? {
        guard let first = draft.first, let last = draft.last else { return nil }
        let shape: Mark.Shape
        switch tool {
        case .arrow: shape = .arrow(first, last)
        case .box: shape = .box(first, last)
        case .pen: shape = .pen(draft)
        case .cover: shape = .cover(first, last)
        case .text, .crop: return nil
        }
        return Mark(shape, color)
    }

    func finishDrag() {
        if let mark = draftMark { markup.add(mark) }
        if tool == .crop, let first = draft.first, let last = draft.last { markup.crop(from: first, to: last) }
        draft = []
    }

    /// Goes through the same checks as a copied picture. Covered text is read no more, so it cannot be found by searching either.
    func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            guard let png = await LibraryModel.png(try await Self.render(markup, picture)) else { throw CodedError(.internalError) }
            let notice = await capture.saveEdited(png)
            if case .saved = notice { isSaved = true } else { problem = notice }
        } catch { problem = .failed((error as? CodedError)?.code ?? .internalError) }
    }

    @concurrent
    private nonisolated static func render(_ markup: Markup, _ picture: RawPicture) async throws -> RawPicture { try markup.render(picture) }
}

struct EditorView: View {
    let language: LanguageModel
    @Bindable var model: EditorModel
    let askText: () -> String?
    let close: () -> Void

    var body: some View {
        let text = language.text
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Picker(text(.editorTool), selection: $model.tool) {
                    ForEach(EditorModel.Tool.allCases, id: \.self) { tool in
                        Image(systemName: tool.symbol).accessibilityLabel(text(tool.name)).help(text(tool.name)).tag(tool)
                    }
                }
                .pickerStyle(.segmented).fixedSize()
                HStack(spacing: 6) {
                    ForEach(Mark.Color.allCases, id: \.self) { color in
                        Button { model.color = color } label: {
                            Circle().fill(Color(cgColor: color.cgColor)).frame(width: 18, height: 18)
                                .overlay { Circle().strokeBorder(.primary, lineWidth: model.color == color ? 3 : 0.5) }
                        }
                        .buttonStyle(.plain).accessibilityLabel(text(color.name))
                        .accessibilityAddTraits(model.color == color ? .isSelected : [])
                    }
                }
                Button(text(.actionUndo)) { model.markup.undo() }.disabled(!model.markup.canUndo)
                Spacer()
                Button(text(.actionCancel), action: close)
                Button(text(.editorSave)) { Task { await model.save() } }
                    .keyboardShortcut(.defaultAction).disabled(model.isSaving || !model.markup.canUndo)
            }
            .labelsHidden()
            .padding(10)
            Divider()
            canvas.padding(12)
            Group {
                if let problem = model.problem { Label(text(problem), systemImage: "exclamationmark.triangle") } else {
                    Text(verbatim: text(model.tool == .cover ? .editorCoverNote : .editorNote)).foregroundStyle(.secondary)
                }
            }
            .font(.callout).padding(.bottom, 10)
        }
        .frame(minWidth: 720, minHeight: 480)
        .onChange(of: model.isSaved) { if model.isSaved { close() } }
    }

    private var canvas: some View {
        GeometryReader { area in
            let size = model.markup.size
            let scale = min(area.size.width / size.width, area.size.height / size.height, 2)
            let shown = CGSize(width: size.width * scale, height: size.height * scale)
            Canvas { context, _ in
                context.draw(Image(nsImage: model.image), in: CGRect(origin: .zero, size: shown))
                context.withCGContext { context in
                    context.saveGState()
                    context.clip(to: CGRect(origin: .zero, size: shown))
                    context.scaleBy(x: scale, y: scale)
                    model.markup.draw(model.markup.marks + [model.draftMark].compactMap(\.self), in: context)
                    context.restoreGState()
                }
                if let crop = cropArea {
                    var outside = Path(CGRect(origin: .zero, size: shown))
                    let inside = CGRect(x: crop.minX * scale, y: crop.minY * scale, width: crop.width * scale, height: crop.height * scale)
                    outside.addRect(inside)
                    context.fill(outside, with: .color(.black.opacity(0.6)), style: FillStyle(eoFill: true))
                    context.stroke(Path(inside), with: .color(.white), lineWidth: 1)
                }
            }
            .frame(width: shown.width, height: shown.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                func place(_ point: CGPoint) -> CGPoint {
                    CGPoint(x: min(max(point.x / scale, 0), size.width), y: min(max(point.y / scale, 0), size.height))
                }
                if model.draft.isEmpty { model.draft = [place(drag.startLocation)] }
                if model.tool == .pen { model.draft.append(place(drag.location)) } else { model.draft = [model.draft[0], place(drag.location)] }
            }.onEnded { _ in
                if model.tool == .text, let place = model.draft.first {
                    model.draft = []
                    if let text = askText() { model.markup.add(Mark(.text(place, text), model.color)) }
                } else { model.finishDrag() }
            })
            .accessibilityElement().accessibilityLabel(language.text(.editorPicture))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var cropArea: CGRect? {
        if model.tool == .crop, let first = model.draft.first, let last = model.draft.last { return Markup.area(first, last) }
        return model.markup.crop
    }
}

extension EditorModel.Tool {
    var symbol: String {
        switch self {
        case .arrow: "arrow.up.right"
        case .box: "rectangle"
        case .pen: "scribble"
        case .text: "textformat"
        case .cover: "rectangle.fill"
        case .crop: "crop"
        }
    }

    var name: TextKey {
        switch self {
        case .arrow: .toolArrow
        case .box: .toolBox
        case .pen: .toolPen
        case .text: .toolText
        case .cover: .toolCover
        case .crop: .toolCrop
        }
    }
}

extension Mark.Color {
    var name: TextKey {
        switch self {
        case .red: .colorRed
        case .yellow: .colorYellow
        case .green: .colorGreen
        case .blue: .colorBlue
        case .white: .colorWhite
        }
    }
}

/// Receives ⌘Z itself. The drawing area has no keyboard focus, so SwiftUI would not pass the command on.
final class EditorWindow: NSWindow {
    var onUndo: (() -> Void)?
    var canUndo: (() -> Bool)?
    @objc func undo(_ sender: Any?) { onUndo?() }

    /// Without this the window looks at its own, empty undo list and the menu command stays off.
    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(undo(_:)) ? canUndo?() ?? false : super.validateMenuItem(menuItem)
    }
}

extension Selector {
    /// The Undo command of the Edit menu.
    static let undoCommand = #selector(EditorWindow.undo(_:))
}

/// One window for each picture that is being edited.
@MainActor
final class EditorWindows: NSObject, NSWindowDelegate {
    private let environment: AppEnvironment
    private let actions: RecordActions
    private(set) var models: [NSWindow: EditorModel] = [:]

    init(environment: AppEnvironment) {
        self.environment = environment
        actions = RecordActions(library: environment.library, language: environment.language)
    }

    /// Unsaved drawings are kept while they are hidden.
    func hide() { for window in models.keys { window.orderOut(nil) } }
    func showAgain() { for window in models.keys where !window.isVisible { window.orderFront(nil) } }

    func open(_ record: Record) {
        guard record.kind == .image else { return }
        Task {
            guard let picture = await environment.library.picture(of: record.id) else { return }
            // It may have been locked while the picture was read.
            guard !environment.lock.isLocked else { return }
            do { show(try EditorModel(picture: picture, capture: environment.protection.capture)) } catch {
                environment.library.report(.internalError)
            }
        }
    }

    private func show(_ model: EditorModel) {
        let window = EditorWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 680), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.contentView = NSHostingView(rootView: EditorView(
            language: environment.language, model: model, askText: { [actions] in actions.ask(.editorText) },
            close: { [weak window] in window?.performClose(nil) }))
        window.title = environment.language.text(.editorTitle)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.sharingType = ShelfController.sharing
        window.delegate = self
        window.onUndo = { model.markup.undo() }
        window.canUndo = { model.markup.canUndo }
        window.center()
        models[window] = model
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let model = models[sender], !model.isSaved, model.markup.canUndo else { return true }
        return actions.confirm(environment.language.text(.editorDiscardTitle), .editorDiscardDetail, .editorDiscard)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        models[window] = nil
        window.contentView = nil
    }
}
