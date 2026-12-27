import Foundation

public enum ItemKind: String, Sendable, Codable, CaseIterable { case text, link, image }

/// Uncompressed RGBA pixels. The app shows only these, so it never decodes a picture that someone else made.
public struct RawPicture: Sendable, Equatable {
    public static let maximumSide = 8_192
    public let width: Int
    public let height: Int
    /// Four bytes per pixel, alpha premultiplied, without padding.
    public let pixels: Data

    public init?(width: Int, height: Int, pixels: Data) {
        guard (1...Self.maximumSide).contains(width), (1...Self.maximumSide).contains(height),
              pixels.count == width * height * 4 else { return nil }
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

public enum Limits {
    public static let textBytes = 1_000_000
    public static let richTextBytes = 5_000_000
    public static let imageBytes = 60_000_000
    public static let imagePixels = 50_000_000
    public static let linkCharacters = 8_000
    public static let recognizedCharacters = 200_000
    public static let thumbnailSide = 360
}
