import Core
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
@testable import Parsers

/// Draws black text on white, like a screenshot.
private func drawing(_ lines: [String], width: Int = 900, height: Int = 300, size: CGFloat = 32) throws -> CGImage {
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
    for (index, line) in lines.enumerated() {
        let text = NSAttributedString(string: line, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        context.textPosition = CGPoint(x: 30, y: CGFloat(height) - size * 1.8 * CGFloat(index + 1))
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
    }
    return try #require(context.makeImage())
}

private func file(_ image: CGImage, _ type: String, _ properties: [CFString: Any] = [:]) throws -> Data {
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, type as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

@Suite struct PictureTests {
    @Test(arguments: ["public.png", "public.tiff", "public.jpeg", "com.compuserve.gif"])
    func acceptedFormatsBecomePlainPixels(_ type: String) throws {
        let picture = try PictureParser.decode(try file(try drawing(["x"], width: 123, height: 45), type))
        #expect(picture.width == 123 && picture.height == 45)
        #expect(picture.pixels.count == 123 * 45 * 4)
        #expect(picture.pixels.suffix(4).allSatisfy { $0 > 250 })
    }

    @Test func otherFormatsAreRefused() throws {
        #expect(throws: CodedError(.contentUnsupported)) {
            try PictureParser.decode(try file(try drawing(["x"], width: 64, height: 64), "com.microsoft.bmp"))
        }
        for junk in [Data(), Data("<svg xmlns='http://www.w3.org/2000/svg'/>".utf8), Data("%PDF-1.4".utf8), Data(repeating: 0xFF, count: 5_000)] {
            #expect(throws: CodedError.self) { try PictureParser.decode(junk) }
        }
    }

    @Test func rotationIsApplied() throws {
        let data = try file(try drawing(["x"], width: 100, height: 50), "public.jpeg", [kCGImagePropertyOrientation: 6])
        let picture = try PictureParser.decode(data)
        #expect(picture.width == 50 && picture.height == 100)
    }

    /// A small file with very many pixels.
    @Test func enormousSizesAreRefused() throws {
        let context = try #require(CGContext(data: nil, width: 8_000, height: 6_300, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        let png = try file(try #require(context.makeImage()), "public.png")
        #expect(png.count < 1_000_000)
        #expect(throws: CodedError(.contentTooLarge)) { try PictureParser.decode(png) }
    }

    /// Damaged files must end in an error or a picture, never in a crash.
    @Test func damagedFilesDoNotCrash() throws {
        for type in ["public.png", "public.tiff", "public.jpeg", "com.compuserve.gif"] {
            let good = try file(try drawing(["x"], width: 60, height: 40), type)
            var random = SystemRandomNumberGenerator()
            for _ in 0..<150 {
                var bad = good
                for _ in 0..<4 { bad[Int.random(in: 0..<bad.count, using: &random)] = .random(in: 0...255, using: &random) }
                do { _ = try PictureParser.decode(bad.prefix(Int.random(in: 1...bad.count, using: &random))) } catch is CodedError {}
            }
        }
    }
}

@Suite struct ReadingTests {
    @Test func readsNumbersAndTurkish() throws {
        try TextReader.prepare()
        let image = try drawing(["Çağrı şöyle dedi: ığdır, İzmir", "4111 1111 1111 1111", "TR33 0006 1005 1978 6457 8413 26"])
        let text = try TextReader.read(try PictureParser.redraw(image))
        #expect(text.contains("4111 1111 1111 1111"))
        #expect(text.replacing(" ", with: "").contains("TR330006100519786457841326"))
        #expect(text.contains("Çağrı şöyle dedi: ığdır"), "read as: \(text)")
        // macOS 26 reads the dotted capital letter without its dot. SearchTests checks that both are found.
        #expect(text.contains("İzmir") || text.contains("Izmir"), "read as: \(text)")
        #expect(try TextReader.read(try PictureParser.redraw(try drawing([]))).isEmpty)
    }
}

@Suite struct FormattedTextTests {
    @Test(arguments: [
        (#"{\rtf1\ansi {\b bold} text}"#, "bold text"),
        (#"{\rtf1\ansi{\fonttbl{\f0 Helvetica;}}{\colortbl;\red0\green0\blue0;}{\*\generator x;}\f0 a\par b\tab c\line d}"#, "a\nb\tc\nd"),
        (#"{\rtf1\ansi\ansicpg1254 \'fd\'f0\'fe \'dd}"#, "ığş İ"),
        (#"{\rtf1\ansi\uc1 \u305?\u-3905?x}"#, "ı\u{F0BF}x"), (#"{\rtf1\uc0\u55357\u56832 !}"#, "😀!"), (#"{\rtf1\uc2 \u305 ab{\uc0\u305 c}}"#, "ııc"),
        (#"{\rtf1 a\{b\}\\c\~d}"#, "a{b}\\c\u{A0}d"), (#"{\rtf1 4111 {\b 1111} 1111\par 1111}"#, "4111 1111 1111\n1111"),
        (#"{\rtf1 a{\pict\wmetafile8 0102}b{\info{\title t}}c}"#, "abc"), (#"{\rtf1 a{\v hidden}b}"#, "ahiddenb"),
        (#"{\rtf1 a\bin3 }}}b}"#, "ab"), (#"{\rtf1 a\bin99999999999999999999 b"#, "a"), (#"{\rtf"#, ""), (#"{\rtf1 a}}}}b"#, "a"), (#"{\rtf1 \'zz\"#, ""),
        ("{\\rtf1 one\ntwo\\\nthree}", "onetwo\nthree"),
    ])
    func rtfBecomesPlain(_ rtf: String, _ text: String) throws { #expect(try FormattedText.plainText(rtf: Data(rtf.utf8)) == text) }

    @Test func onlyRTFIsReadAsRTF() {
        #expect(throws: CodedError(.contentDamaged)) { try FormattedText.plainText(rtf: Data("plain".utf8)) }
    }

    @Test(arguments: ["{", "\\", "\\'", "\\u1 ", "\\bin1 ", "{\\*", "\\uc9999999 \\u1 "]) func hugeRTFIsFast(_ piece: String) throws {
        let start = ContinuousClock.now
        _ = try FormattedText.plainText(rtf: Data(("{\\rtf1 " + String(repeating: piece, count: 1_000_000 / piece.utf8.count)).utf8))
        #expect(start.duration(to: .now) < .seconds(10))
    }

    @Test(arguments: [
        ("<p>one</p><p>two &amp; three</p>", "one\ntwo & three"), ("a<br>b", "a\nb"), ("a  \n b", "a b"), ("&#305;&#x131;&lt;", "ıı<"),
        ("<head><title>t</title></head>x", "x"), ("<header>x</header>", "x"), ("<SCRIPT>alert(1)</script >x", "x"), ("<!-- a > b -->x", "x"),
        ("<b title='1'>x</b>", "x"), ("a & b; c &unknown; d", "a & b; c &unknown; d"), ("<", ""), ("a<!--", "a"), ("&#xFFFFFFFF;", "&#xFFFFFFFF;"),
        ("4111 <i>1111</i> 1111 <b>1111</b>", "4111 1111 1111 1111"),
    ])
    func htmlBecomesPlain(_ html: String, _ text: String) throws {
        #expect(try FormattedText.plainText(html: Data(html.utf8)) == text)
    }

    @Test(arguments: ["<", "<!--", "&", "<script>", "</script", "a "]) func hugeHTMLIsFast(_ piece: String) throws {
        let start = ContinuousClock.now
        _ = try FormattedText.plainText(html: Data(String(repeating: piece, count: 1_000_000 / piece.utf8.count).utf8))
        #expect(start.duration(to: .now) < .seconds(10))
    }
}
