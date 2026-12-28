import AppKit
import Core
import SwiftUI

/// Takes the mouse for one card: click, right click, dragging one or several cards, and cards dropped beside it.
/// SwiftUI can only drag one thing at a time on macOS 14, so this part is AppKit.
struct CardArea: NSViewRepresentable {
    /// What is dragged when the mouse starts on this card.
    struct Drag {
        let ids: Set<UUID>
        let kind: ItemKind
        let items: [(writer: any NSPasteboardWriting, image: NSImage)]
    }

    let kind: ItemKind
    let id: UUID
    /// Gets how many clicks in a row there were.
    let click: (Int) -> Void
    /// Nil leaves right clicks to the view below.
    var menu: (() -> Void)?
    let drag: () -> Drag?
    /// Gets the dropped cards and whether they go behind this one. Nil when cards cannot be moved.
    var drop: ((Set<UUID>, Bool) -> Void)?
    /// For a window in front of everything the cards could be dropped on.
    var coversScreen = false

    func makeNSView(context: Context) -> Area { Area(self) }
    func updateNSView(_ view: Area, context: Context) { view.card = self }

    final class Area: NSView, NSDraggingSource {
        var card: CardArea
        private var start: NSEvent?
        private var dragged: (ids: Set<UUID>, kind: ItemKind)?
        private let mark = CALayer()
        private static let all = NSHashTable<Area>.weakObjects()

        init(_ card: CardArea) {
            self.card = card
            super.init(frame: .zero)
            setAccessibilityElement(false)
            wantsLayer = true
            mark.cornerRadius = 2
            mark.isHidden = true
            layer?.addSublayer(mark)
            registerForDraggedTypes([.string, .png])
            Self.all.add(self)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        /// Scrolling and, where this card has no menu, right clicks go to the views below.
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            switch event.type {
            case .rightMouseDown: return card.menu == nil ? nil : super.hitTest(point)
            case .leftMouseDown where event.modifierFlags.contains(.control): return card.menu == nil ? nil : super.hitTest(point)
            case .leftMouseDown, .leftMouseDragged, .leftMouseUp: return super.hitTest(point)
            default: return nil
            }
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        // MARK: Clicking

        override func rightMouseDown(with event: NSEvent) { card.menu?() }

        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { card.menu?() } else { start = event }
        }

        override func mouseUp(with event: NSEvent) {
            defer { start = nil }
            if start != nil, bounds.contains(convert(event.locationInWindow, from: nil)) { card.click(event.clickCount) }
        }

        // MARK: Dragging

        override func mouseDragged(with event: NSEvent) {
            guard let start, hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y) > 4 else { return }
            self.start = nil
            guard let drag = card.drag() else { return }
            let point = convert(start.locationInWindow, from: nil)
            dragged = (drag.ids, drag.kind)
            let items = drag.items.enumerated().map { index, item in
                let result = NSDraggingItem(pasteboardWriter: item.writer), shift = CGFloat(min(index, 5)) * 6
                result.setDraggingFrame(
                    NSRect(x: point.x - 30 + shift, y: point.y - 30 - shift, width: item.image.size.width, height: item.image.size.height),
                    contents: item.image)
                return result
            }
            beginDraggingSession(with: items, event: start, source: self).draggingFormation = .pile
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? .copy : [.copy, .move]
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            dragged = nil
            letThrough(false)
            // Nobody took it, so it must not stay on the pasteboard for drags.
            if operation.isEmpty || operation == .move { session.draggingPasteboard.clearContents() }
        }

        /// The shelves cover the whole screen. Away from the own shelf they fade and let the drop reach what is behind them.
        func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
            letThrough(!Self.all.allObjects.contains { $0.isUnder(screenPoint, in: window, card.kind) })
        }

        private func letThrough(_ isOutside: Bool) {
            guard card.coversScreen, let window, window.ignoresMouseEvents != isOutside else { return }
            window.ignoresMouseEvents = isOutside
            window.animator().alphaValue = isOutside ? 0.25 : 1
        }

        /// Whether the current click is on a card.
        static var isUnderPointer: Bool {
            guard let event = NSApp.currentEvent, let window = event.window else { return false }
            return all.allObjects.contains { $0.window === window && $0.shownRect.contains($0.convert(event.locationInWindow, from: nil)) }
        }

        #if DEBUG
        static func frame(at id: UUID, in window: NSWindow) -> NSRect? {
            all.allObjects.first { $0.card.id == id && $0.window === window }.map { window.convertToScreen($0.convert($0.shownRect, to: nil)) }
        }
        #endif

        private func isUnder(_ point: NSPoint, in window: NSWindow?, _ kind: ItemKind) -> Bool {
            guard let own = self.window, own === window, card.kind == kind else { return false }
            return own.convertToScreen(convert(shownRect, to: nil)).contains(point)
        }

        /// `visibleRect` alone can be larger than the view.
        private var shownRect: NSRect { visibleRect.intersection(bounds) }

        // MARK: Dropping

        /// Only cards of the same shelf. Content from other apps is never taken here.
        private func moved(_ info: any NSDraggingInfo) -> Set<UUID>? {
            guard card.drop != nil, let dragged = (info.draggingSource as? Area)?.dragged, dragged.kind == card.kind else { return nil }
            return dragged.ids
        }

        private func isBehind(_ info: any NSDraggingInfo) -> Bool { convert(info.draggingLocation, from: nil).x > bounds.midX }

        override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

        override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
            guard moved(sender) != nil else { return [] }
            scrollNearEdge(sender)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            mark.backgroundColor = NSColor.controlAccentColor.cgColor
            mark.frame = CGRect(x: isBehind(sender) ? bounds.maxX - 4 : 0, y: 4, width: 4, height: bounds.height - 8)
            mark.isHidden = false
            CATransaction.commit()
            return .move
        }

        override func draggingExited(_ sender: (any NSDraggingInfo)?) { mark.isHidden = true }
        override func draggingEnded(_ sender: any NSDraggingInfo) { mark.isHidden = true }

        override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            guard let ids = moved(sender) else { return false }
            card.drop?(ids, isBehind(sender))
            return true
        }

        /// Brings cards into view that are outside of the row.
        private func scrollNearEdge(_ info: any NSDraggingInfo) {
            guard let clip = enclosingScrollView?.contentView, let document = clip.documentView else { return }
            let x = clip.convert(info.draggingLocation, from: nil).x - clip.bounds.minX
            let step: CGFloat = x < 40 ? -14 : x > clip.bounds.width - 40 ? 14 : 0
            let target = min(max(0, clip.bounds.minX + step), max(0, document.frame.width - clip.bounds.width))
            guard step != 0, target != clip.bounds.minX else { return }
            clip.scroll(to: NSPoint(x: target, y: clip.bounds.minY))
            clip.enclosingScrollView?.reflectScrolledClipView(clip)
        }
    }
}
