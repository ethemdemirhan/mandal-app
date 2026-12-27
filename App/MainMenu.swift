import AppKit
import Localization

/// Built by hand, because menus made by SwiftUI cannot change language while running.
@MainActor
enum MainMenu {
    /// Only visible while a window is open, but it makes the usual shortcuts such as ⌘C work.
    static func make(_ text: Translator, target: AppDelegate) -> NSMenu {
        let main = NSMenu()
        for submenu in [
            menu(Brand.name, [
                item(text(.menuSettings), #selector(AppDelegate.showSettings), ",", target: target),
                .separator(),
                item(text(.menuQuit, Brand.name), #selector(NSApplication.terminate(_:)), "q"),
            ]),
            menu(text(.menuEdit), [
                item(text(.menuUndo), .undoCommand, "z"),
                item(text(.menuRedo), Selector(("redo:")), "z", [.command, .shift]),
                .separator(),
                item(text(.menuCut), #selector(NSText.cut(_:)), "x"),
                item(text(.menuCopy), #selector(NSText.copy(_:)), "c"),
                item(text(.menuPaste), #selector(NSText.paste(_:)), "v"),
                item(text(.menuSelectAll), #selector(NSText.selectAll(_:)), "a"),
            ]),
            menu(text(.menuWindow), [
                item(text(.menuLibrary), #selector(AppDelegate.showLibrary), target: target),
                .separator(),
                item(text(.menuMinimize), #selector(NSWindow.performMiniaturize(_:)), "m"),
                item(text(.menuCloseWindow), #selector(NSWindow.performClose(_:)), "w"),
            ]),
        ] {
            let holder = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            holder.submenu = submenu
            main.addItem(holder)
        }
        return main
    }

    /// Called each time the menu opens, so it always shows the current state.
    static func fillStatus(_ menu: NSMenu, _ text: Translator, _ protection: ProtectionModel, target: AppDelegate) {
        menu.removeAllItems()
        if protection.state == .ready {
            menu.addItem(item(text(.menuShelves), #selector(AppDelegate.toggleShelves), target: target))
            menu.addItem(item(text(.menuLibrary), #selector(AppDelegate.showLibrary), target: target))
            menu.addItem(.separator())
        }
        var lines = [text.status(protection)]
        switch protection.capture.reading {
        case .preparing: lines.append(text(.statusReadingPreparing))
        case .failed: lines.append(text(.statusReadingFailed))
        case .off, .ready: break
        }
        if let notice = protection.capture.lastNotice { lines.append(text(notice)) }
        for line in lines {
            let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        menu.addItem(.separator())
        if protection.state == .ready {
            if protection.settings.enabledKinds.isEmpty {
                menu.addItem(item(text(.menuSetUp), #selector(AppDelegate.showWelcome), target: target))
            } else {
                menu.addItem(item(text(protection.settings.isPaused ? .menuResume : .menuPause),
                                  #selector(AppDelegate.togglePause), target: target))
            }
        }
        for entry in [
            item(text(.menuLog), #selector(AppDelegate.showLog), target: target),
            item(text(.menuSettings), #selector(AppDelegate.showSettings), target: target),
            .separator(),
            item(text(.menuQuit, Brand.name), #selector(NSApplication.terminate(_:))),
        ] { menu.addItem(entry) }
    }

    private static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        for item in items { menu.addItem(item) }
        return menu
    }

    private static func item(
        _ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command,
        target: AppDelegate? = nil
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        // On a Turkish keyboard macOS would turn ⌘, into ⌘Ö.
        item.allowsAutomaticKeyEquivalentLocalization = false
        item.target = target
        return item
    }
}
