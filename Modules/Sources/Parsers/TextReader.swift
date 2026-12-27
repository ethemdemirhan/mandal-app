import Core
import CoreGraphics
import CoreText
import Foundation
import Vision

/// Text recognition on this Mac, for English and Turkish.
public enum TextReader {
    private static let sample = "Sample 2468"

    /// One line of text per line in the picture.
    public static func read(_ picture: RawPicture) throws -> String {
        try read(try PictureParser.image(picture))
    }

    /// Reads a picture of our own. Returns only when recognition really works.
    public static func prepare() throws {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: 600, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CodedError(.ocrFailed) }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 120))
        let font = CTFontCreateWithName("Helvetica" as CFString, 60, nil)
        let text = NSAttributedString(string: sample, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        context.textPosition = CGPoint(x: 40, y: 40)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        guard let image = context.makeImage(), try read(image).contains("2468") else { throw CodedError(.ocrFailed) }
    }

    private static func read(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "tr-TR"]
        // Correction changes digits and keys into words, which would hide them from the check that follows.
        request.usesLanguageCorrection = false
        do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { throw CodedError(.ocrFailed) }
        guard let results = request.results else { throw CodedError(.ocrFailed) }
        let lines = results.compactMap { $0.topCandidates(1).first?.string }
        return String(lines.joined(separator: "\n").prefix(Limits.recognizedCharacters))
    }
}
