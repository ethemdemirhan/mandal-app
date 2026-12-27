import AppKit
import SwiftUI

/// Takes right clicks and Control-clicks only. Every other event goes to the view below, so clicking and dragging stay as they are.
struct RightClickArea: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Area { Area(action) }
    func updateNSView(_ view: Area, context: Context) { view.action = action }

    final class Area: NSView {
        var action: () -> Void

        init(_ action: @escaping () -> Void) {
            self.action = action
            super.init(frame: .zero)
            setAccessibilityElement(false)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let isMenuClick = event.type == .rightMouseDown || event.type == .leftMouseDown && event.modifierFlags.contains(.control)
            return isMenuClick ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action() }
        override func mouseDown(with event: NSEvent) { action() }
    }
}
