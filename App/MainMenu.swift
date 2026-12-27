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
                item(text(.menuUndo), Selector(("undo:")), "z"),
                item(text(.menuRedo), Selector(("redo:")), "z", [.command, .shift]),
                .separator(),
                item(text(.menuCut), #selector(NSText.cut(_:)), "x"),
                item(text(.menuCopy), #selector(NSText.copy(_:)), "c"),
                item(text(.menuPaste), #selector(NSText.paste(_:)), "v"),
                item(text(.menuSelectAll), #selector(NSText.selectAll(_:)), "a"),
            ]),
            menu(text(.menuWindow), [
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

    static func makeStatus(_ text: Translator, target: AppDelegate) -> NSMenu {
        menu("", [
            item(text(.menuLog), #selector(AppDelegate.showLog), target: target),
            item(text(.menuSettings), #selector(AppDelegate.showSettings), target: target),
            .separator(),
            item(text(.menuQuit, Brand.name), #selector(NSApplication.terminate(_:))),
        ])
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
        item.target = target
        return item
    }
}
