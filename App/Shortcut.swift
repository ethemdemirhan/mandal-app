import AppKit
import Carbon

/// The one shortcut that works in every app. A short list keeps out combinations that would break others.
enum Shortcut: String, CaseIterable {
    case controlOptionV, controlShiftV, optionShiftV, controlOptionCommandV

    private var modifiers: Int {
        switch self {
        case .controlOptionV: controlKey | optionKey
        case .controlShiftV: controlKey | shiftKey
        case .optionShiftV: optionKey | shiftKey
        case .controlOptionCommandV: controlKey | optionKey | cmdKey
        }
    }

    var label: String {
        switch self {
        case .controlOptionV: "⌃⌥V"
        case .controlShiftV: "⌃⇧V"
        case .optionShiftV: "⌥⇧V"
        case .controlOptionCommandV: "⌃⌥⌘V"
        }
    }

    var collidesWithVoiceOver: Bool { modifiers & (controlKey | optionKey) == controlKey | optionKey }

    fileprivate func register() -> EventHotKeyRef? {
        var key: EventHotKeyRef?
        // The place of V on Apple's Q keyboards. No permission is needed, and other keys are never seen.
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_V), UInt32(modifiers), EventHotKeyID(signature: 0x5348_4C46, id: 1), GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive), &key)
        return status == noErr ? key : nil
    }
}

@MainActor
final class HotKey {
    private static var action: (() -> Void)?
    private static var hasHandler = false
    private var key: EventHotKeyRef?

    /// False when another app already owns the shortcut.
    func use(_ shortcut: Shortcut, action: @escaping () -> Void) -> Bool {
        if let key { UnregisterEventHotKey(key) }
        Self.action = action
        if !Self.hasHandler {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            Self.hasHandler = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                MainActor.assumeIsolated { HotKey.action?() }
                return noErr
            }, 1, &type, nil, nil) == noErr
        }
        key = shortcut.register()
        return key != nil && Self.hasHandler
    }
}
