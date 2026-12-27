import Foundation

enum Folding {
    /// Turkish and English readers both find what they mean: I, ı, İ and i are the same letter here, and accents do not matter.
    static func fold(_ text: String) -> String {
        text.replacing("ı", with: "i").replacing("İ", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func words(_ text: String) -> [String] { fold(text).split(whereSeparator: \.isWhitespace).map(String.init) }
}
