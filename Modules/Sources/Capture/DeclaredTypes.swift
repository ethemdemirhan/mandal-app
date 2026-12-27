import AppKit
import ApplicationServices

/// The types that the copying app really offered.
///
/// AppKit also lists types that macOS makes from them. Asking for such a text makes macOS read foreign RTF or HTML
/// inside this process, and only the parser service may do that.
@MainActor
enum DeclaredTypes {
    static func read(_ name: NSPasteboard.Name) -> Set<NSPasteboard.PasteboardType> {
        var created: Pasteboard?
        guard PasteboardCreate(name.rawValue as CFString, &created) == noErr, let board = created else { return [] }
        _ = PasteboardSynchronize(board) // only tells whether anything changed
        var count = 0
        guard PasteboardGetItemCount(board, &count) == noErr else { return [] }
        var types: Set<String> = []
        for index in 0..<count {
            var item: PasteboardItemID?
            var list: CFArray?
            guard PasteboardGetItemIdentifier(board, index + 1, &item) == noErr, let item,
                  PasteboardCopyItemFlavors(board, item, &list) == noErr, let names = list as? [String] else { continue }
            for name in names {
                var flags = PasteboardFlavorFlags()
                guard PasteboardGetItemFlavorFlags(board, item, name as CFString, &flags) == noErr,
                      !flags.contains(.systemTranslated) else { continue }
                types.insert(name)
            }
        }
        // UTF-16 made from formatted text carries no flag, but then UTF-8 is missing. An app that offers UTF-16 alone is fine.
        let isFormatted = !types.isDisjoint(with: ["public.rtf", "public.html", "com.apple.flat-rtfd", "com.apple.webarchive"])
        if !isFormatted, types.contains("public.utf16-plain-text") { types.insert("public.utf8-plain-text") }
        return Set(types.map { .init($0) })
    }
}
