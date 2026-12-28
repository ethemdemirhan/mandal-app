import AppKit
import Core
import Localization
import Shelves
import Storage
import SwiftUI

extension ItemKind {
    static let shelfOrder: [ItemKind] = [.image, .text, .link]
    var shelfName: TextKey { switch self { case .image: .shelfImages; case .text: .shelfTexts; case .link: .shelfLinks } }
}

/// Takes the keyboard without making this app the active one, so the user's app stays in front.
private final class ShelfPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }

    /// ⌘ combinations arrive here first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool { onKey?(event) == true || super.performKeyEquivalent(with: event) }
}

@MainActor
@Observable
final class ShelfModel {
    var state = ShelfState()
    /// The card shown large, with its full content.
    var preview: Preview?
    /// Grows each time the shelves open. The cards swing then.
    var opening = 0
    /// What the menu bar, the Dock and the camera take from the screen. The shelves stay out of it.
    var insets = EdgeInsets()
    enum Preview { case text(String), picture(NSImage) }
}

/// Opens, closes and controls the shelves.
@MainActor
final class ShelfController: NSObject, NSWindowDelegate {
    private let environment: AppEnvironment
    let model = ShelfModel()
    private let search: SearchModel
    private let hotKey = HotKey()
    private var panel: ShelfPanel?
    private lazy var actions = RecordActions(library: environment.library, language: environment.language)
    var onLibrary: (() -> Void)?
    var onEdit: ((Record) -> Void)?
    private var edgeMonitor: Any?
    private var edgeTimer: Task<Void, Never>?
    private var library: LibraryModel { environment.library }

    init(environment: AppEnvironment) {
        self.environment = environment
        search = SearchModel(library: environment.library, preferences: environment.preferences, log: environment.log)
        super.init()
        search.onResult = { [weak self] in self.map { $0.model.state.apply($0.search.hits) } }
    }

    func start() {
        library.onChange = { [weak self] in self?.refresh() }
        environment.preferences.onShortcutChange = { [weak self] in self?.registerShortcut() }
        registerShortcut()
        edgeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
    }

    private func registerShortcut() {
        let isFree = hotKey.use(environment.preferences.shortcut) { [weak self] in self?.toggle() }
        environment.preferences.isShortcutTaken = !isFree
    }

    private func refresh() {
        model.state.show(library.records, kinds: ItemKind.shelfOrder.filter(environment.preferences.shelves.contains))
        search.repeatSearch()
    }

    // MARK: Opening

    func toggle() {
        if panel?.isVisible == true { return close() }
        let isAsked = environment.lock.isLocked
        environment.lock.whenOpen { [weak self] in
            self?.staysOpenUntil = isAsked ? .now + .milliseconds(1_500) : nil
            self?.open()
        }
    }

    /// While the window for Touch ID disappears, macOS gives the keyboard to the app that had it before.
    private var staysOpenUntil: ContinuousClock.Instant?

    private func open() {
        guard environment.protection.state == .ready, let screen = Self.pointerScreen() else { return }
        refresh()
        model.state.reset()
        search.search("")
        model.preview = nil
        let panel = panel ?? makePanel()
        self.panel = panel
        let whole = screen.frame, free = screen.visibleFrame
        model.insets = EdgeInsets(
            top: whole.maxY - free.maxY, leading: free.minX - whole.minX, bottom: free.minY - whole.minY, trailing: whole.maxX - free.maxX)
        let isCalm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(whole, display: true)
        panel.alphaValue = isCalm ? 1 : 0
        panel.makeKeyAndOrderFront(nil)
        model.opening += 1
        guard !isCalm else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    func close() {
        staysOpenUntil = nil
        model.preview = nil
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        // The menu of ⌘K also takes the keyboard for a moment.
        if isShowingMenu { return }
        guard let end = staysOpenUntil, .now < end else { return close() }
        Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            if let panel = self?.panel, panel.isVisible { panel.makeKeyAndOrderFront(nil) }
        }
    }

    private static func pointerScreen() -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    private func makePanel() -> ShelfPanel {
        let panel = ShelfPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Set on purpose: otherwise clicks between the cards would reach the app below.
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        // Asks macOS to leave the shelves out of screen sharing.
        panel.sharingType = Self.sharing
        panel.title = Brand.name
        panel.delegate = self
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
        panel.contentView = NSHostingView(rootView: ShelvesView(
            language: environment.language, library: library, preferences: environment.preferences, model: model, results: search, copy: { [weak self] in self?.copySelection() },
            search: { [weak self] in self?.type($0) }, menu: { [weak self] in self?.showMenu() }, cardMenu: { [weak self] in self?.showMenu(for: $0) }, leave: { [weak self] in self?.leave() }))
        return panel
    }

    /// Trials can be photographed, unless `--private` asks for the real behavior.
    private static var isTrial: Bool {
        #if DEBUG
        CommandLine.arguments.contains(Trial.argument) && !CommandLine.arguments.contains("--private")
        #else
        false
        #endif
    }

    /// Also for the Library, which shows the same content.
    static var sharing: NSWindow.SharingType { isTrial ? .readOnly : .none }

    // MARK: Pointer at the top edge

    /// A resting pointer never brings up the question for Touch ID.
    private func pointerMoved() {
        edgeTimer?.cancel()
        edgeTimer = nil
        guard environment.preferences.opensAtEdge, panel?.isVisible != true, Self.isAtEdge() else { return }
        edgeTimer = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            if Self.isAtEdge(), NSEvent.pressedMouseButtons == 0, let self, !self.environment.lock.isLocked { self.toggle() }
        }
    }

    /// Not while a full-screen app hides the menu bar.
    private static func isAtEdge() -> Bool {
        guard let screen = pointerScreen(), screen.visibleFrame.maxY < screen.frame.maxY else { return false }
        return NSEvent.mouseLocation.y >= screen.frame.maxY - 2
    }

    // MARK: Keyboard

    /// Returns true when the key was used here. Everything else reaches the search field.
    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k": showMenu()
            case "c": copySelection(closing: false)
            case "z": Task { await library.undo() }
            case "a": model.state.selectAll()
            default: return false
            }
            return true
        }
        guard flags.isEmpty || flags == .shift else { return false }
        let isTyping = !model.state.query.isEmpty
        switch event.specialKey {
        case .leftArrow?: move(.left, flags)
        case .rightArrow?: move(.right, flags)
        case .upArrow?: move(.up, flags)
        case .downArrow?: move(.down, flags)
        case .carriageReturn?, .enter?: copySelection()
        case .delete? where !isTyping, .deleteForward? where !isTyping: trash()
        default:
            switch event.keyCode {
            case 53: back()
            case 49 where !isTyping || model.preview != nil: togglePreview()
            default: return false
            }
        }
        return true
    }

    private func move(_ direction: ShelfState.Direction, _ flags: NSEvent.ModifierFlags) {
        model.state.move(direction, extending: flags == .shift)
        if model.preview != nil { showPreview() }
        announce()
    }

    /// The last text for VoiceOver. The self-check reads it.
    private(set) var announced = ""

    /// The keyboard stays in the search field, so VoiceOver does not notice by itself which card is chosen.
    private func announce() {
        guard let panel, let record = model.state.focused else { return }
        announced = CardView.label(record, environment.language.text)
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: announced, .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
    }

    /// A click beside the cards closes the preview or the shelves.
    private func leave() { if model.preview != nil { model.preview = nil } else { close() } }

    /// Esc: closes the preview, then empties the search, then closes the shelves.
    private func back() {
        if model.preview != nil { model.preview = nil } else if !model.state.query.isEmpty { type("") } else { close() }
    }

    func type(_ text: String) {
        // SwiftUI may report the same text again, for example when the field gets the focus.
        guard text != model.state.query else { return }
        model.preview = nil
        model.state.query = text
        search.search(text)
    }

    #if DEBUG
    /// The self-check presses keys without the real keyboard.
    var isOpen: Bool { panel?.isVisible == true }
    var coversScreen: Bool { panel.map { $0.frame == $0.screen?.frame } ?? false }

    /// Clicks through the event queue, like a real mouse. `point` counts from the lower left corner of the screen.
    func click(_ point: NSPoint, _ flags: NSEvent.ModifierFlags = []) throws {
        guard let panel else { throw CodedError(.internalError) }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { throw CodedError(.internalError) }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// The middle of a card on the screen.
    func center(of record: Record) -> NSPoint? {
        panel.flatMap { CardArea.Area.frame(at: record.id, in: $0) }.map { NSPoint(x: $0.midX, y: $0.midY) }
    }

    func press(_ event: NSEvent) {
        if event.modifierFlags.contains(.command) { _ = panel?.performKeyEquivalent(with: event) } else { panel?.sendEvent(event) }
    }
    #endif

    // MARK: Actions

    /// Not named `copy`: NSObject has a method with that name and a call would reach it instead.
    private func copySelection(closing: Bool = true) {
        Task {
            await search.waitForResult()
            let records = model.state.selected
            if !records.isEmpty, await library.copy(records), closing { close() }
        }
    }

    private func trash() {
        let ids = model.state.selection
        guard !ids.isEmpty else { return }
        model.preview = nil
        Task { await library.trash(ids) }
    }

    private func togglePreview() { if model.preview == nil { showPreview() } else { model.preview = nil } }

    private func showPreview() {
        guard let record = model.state.focused else { return }
        Task {
            var preview: ShelfModel.Preview?
            if record.kind == .image {
                if let picture = await library.picture(of: record.id) {
                    do { preview = .picture(NSImage(cgImage: try picture.image(), size: .zero)) } catch { preview = nil }
                }
            } else { preview = await library.text(of: record.id).map { .text($0) } }
            // The user may have moved on meanwhile.
            if model.state.focus == record.id { model.preview = preview }
        }
    }

    // MARK: Menu of ⌘K

    private var isShowingMenu = false

    private func showMenu() {
        guard let view = panel?.contentView else { return }
        let menu = makeMenu()
        show(menu, menu.items.first, at: NSPoint(x: view.bounds.midX - 100, y: view.isFlipped ? model.insets.top + 60 : view.bounds.maxY - model.insets.top - 60), in: view)
    }

    /// The same menu, beside the pointer.
    private func showMenu(for id: UUID) {
        guard let panel, let view = panel.contentView else { return }
        show(makeMenu(for: id), nil, at: view.convert(panel.mouseLocationOutsideOfEventStream, from: nil), in: view)
    }

    private func show(_ menu: NSMenu, _ item: NSMenuItem?, at point: NSPoint, in view: NSView) {
        isShowingMenu = true
        menu.popUp(positioning: item, at: point, in: view)
        isShowingMenu = false
        panel?.makeKey()
    }

    /// A right click on a card outside the selection selects that card alone.
    func makeMenu(for id: UUID) -> NSMenu {
        if !model.state.selection.contains(id) { model.state.select(id) }
        return makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let text = environment.language.text, records = model.state.selected, menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: TextKey, _ action: Selector, _ isEnabled: Bool) {
            let item = NSMenuItem(title: text(title), action: action, keyEquivalent: "")
            item.target = self
            item.isEnabled = isEnabled
            menu.addItem(item)
        }
        add(.actionCopy, #selector(menuCopy), !records.isEmpty)
        add(.actionPreview, #selector(menuPreview), !records.isEmpty)
        add(!records.isEmpty && records.allSatisfy(\.isPinned) ? .actionUnpin : .actionPin, #selector(menuPin), !records.isEmpty)
        func submenu(_ title: TextKey, _ entries: [(name: String, isOn: Bool, action: () -> Void)], _ last: TextKey, _ action: @escaping () -> Void) {
            let list = NSMenu()
            list.autoenablesItems = false
            for entry in entries { list.addItem(ActionItem(entry.name, isOn: entry.isOn, entry.action)) }
            list.addItem(.separator())
            list.addItem(ActionItem(text(last), isOn: false, action))
            let item = NSMenuItem(title: text(title), action: nil, keyEquivalent: "")
            item.submenu = list
            item.isEnabled = !records.isEmpty
            menu.addItem(item)
        }
        if records.count == 1, records[0].kind == .image { add(.actionMarkUp, #selector(menuMarkUp), true) }
        let ids = Set(records.map(\.id)), actions = actions
        var library = LibraryState()
        library.show(self.library.records, folders: self.library.folders)
        submenu(.actionMove, [(text(.folderNone), records.allSatisfy { $0.folder == nil }, { actions.move(ids, to: nil) })] + library.tree.map { entry in
            (String(repeating: "    ", count: entry.depth) + entry.folder.name, records.allSatisfy { $0.folder == entry.folder.id },
             { actions.move(ids, to: entry.folder.id) })
        }, .folderNew) { actions.newFolder(for: ids) }
        submenu(.libraryTags, library.tags.map { tag in
            let isOn = records.allSatisfy { $0.has(tag) }
            return (tag, isOn, { actions.setTag(tag, !isOn, on: ids) })
        }, .tagNew) { actions.newTag(for: ids) }
        add(.actionDelete, #selector(menuDelete), !records.isEmpty)
        menu.addItem(.separator())
        add(.actionSelectShelf, #selector(menuSelectAll), !records.isEmpty)
        add(.actionUndo, #selector(menuUndo), self.library.canUndo)
        menu.addItem(.separator())
        add(.menuLibrary, #selector(menuLibrary), true)
        return menu
    }

    @objc private func menuMarkUp() {
        guard let record = model.state.focused else { return }
        close()
        onEdit?(record)
    }

    @objc private func menuLibrary() {
        close()
        onLibrary?()
    }

    @objc private func menuCopy() { copySelection() }
    @objc private func menuPreview() { showPreview() }
    @objc private func menuDelete() { trash() }
    @objc private func menuSelectAll() { model.state.selectAll() }
    @objc private func menuUndo() { Task { await library.undo() } }
    @objc private func menuPin() { let records = model.state.selected; Task { await library.togglePin(records) } }
}

/// A menu item that runs a closure.
private final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, isOn: Bool, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("Not used") }

    @objc private func chosen() { run() }
}
